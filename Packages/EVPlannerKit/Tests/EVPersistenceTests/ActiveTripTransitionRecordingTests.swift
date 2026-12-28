import EVApplication
import EVCore
import EVDomain
import Foundation
import Testing
@testable import EVPersistence

/// Exercises `PersistenceStore.recordTransition` against a real
/// `ModelContainer` (both `LocalStore` and `SyncedStore` configurations),
/// not the in-memory fakes every use-case test uses. Those fakes model the
/// optimistic-concurrency contract correctly but cannot prove anything about
/// real SwiftData save behavior — exactly the gap that let this method's
/// doc comment overclaim single-transaction cross-store atomicity in the
/// first place (Codex stop-hook review, Slice 10, round 2).
// See CloudKitSchemaLintTests.swift's `.serialized` comment for why every
// suite in this target uses it.
@Suite("ActiveTripTransitionRecording", .serialized)
struct ActiveTripTransitionRecordingTests {
    @Test func recordTransitionPersistsBothTheTripAndItsCheckpoint() async throws {
        let store = PersistenceStore(modelContainer: try PersistenceContainerFactory.makeContainer(inMemory: true))
        let planID = TripPlanID()
        let revisionID = TripPlanRevisionID()
        let trip = try PersistenceFixtures.activeTrip(
            tripPlanID: planID, revisionID: revisionID, state: .driving(legIndex: 0), totalLegCount: 1
        )
        let checkpoint = PersistenceFixtures.tripCheckpoint(
            tripPlanID: planID, activeTripID: trip.id, revisionID: revisionID, state: trip.state
        )

        try await store.recordTransition(trip, checkpoint: checkpoint, expectingPrevious: nil)

        #expect(try await store.fetch(id: trip.id) == trip)
        #expect(try await store.fetchLatest(forPlan: planID) == checkpoint)
    }

    @Test func mismatchedExpectingPreviousThrowsAndPersistsNeitherRecord() async throws {
        let store = PersistenceStore(modelContainer: try PersistenceContainerFactory.makeContainer(inMemory: true))
        let planID = TripPlanID()
        let revisionID = TripPlanRevisionID()
        let initial = try PersistenceFixtures.activeTrip(
            tripPlanID: planID, revisionID: revisionID, state: .preparing, totalLegCount: 1
        )
        try await store.recordTransition(
            initial,
            checkpoint: PersistenceFixtures.tripCheckpoint(
                tripPlanID: planID, activeTripID: initial.id, revisionID: revisionID, state: initial.state
            ),
            expectingPrevious: nil
        )

        let staleExpectation = try initial.transitioning(to: .driving(legIndex: 0))
        let attempted = try staleExpectation.transitioning(to: .arrived)
        let attemptedCheckpoint = PersistenceFixtures.tripCheckpoint(
            tripPlanID: planID, activeTripID: attempted.id, revisionID: revisionID, state: attempted.state
        )

        await #expect(throws: ActiveTripTransitionError.staleActiveTrip) {
            try await store.recordTransition(attempted, checkpoint: attemptedCheckpoint, expectingPrevious: staleExpectation)
        }

        // Neither the trip nor the checkpoint moved past the state that was
        // actually persisted — the stale-expectation failure must not leave
        // a half-applied write behind.
        #expect(try await store.fetch(id: initial.id)?.state == .preparing)
        #expect(try await store.fetchLatest(forPlan: planID)?.state == .preparing)
    }

    /// Proof for the corrected ordering (Codex stop-hook review, Slice 10,
    /// round 2): the checkpoint-uniqueness pre-condition is validated
    /// *before* either save runs, so a caller error on the checkpoint half
    /// of the pair can never leave the trip half updated to a new value it
    /// was never durably paired with. A second `recordTransition` call
    /// reusing the first call's already-persisted checkpoint id triggers
    /// exactly this: it must fail before touching the trip record at all.
    @Test func duplicateCheckpointIDFailsBeforeTheTripRecordIsMutated() async throws {
        let store = PersistenceStore(modelContainer: try PersistenceContainerFactory.makeContainer(inMemory: true))
        let planID = TripPlanID()
        let revisionID = TripPlanRevisionID()
        let checkpointID = TripCheckpointID()
        let initial = try PersistenceFixtures.activeTrip(
            tripPlanID: planID, revisionID: revisionID, state: .preparing, totalLegCount: 1
        )
        try await store.recordTransition(
            initial,
            checkpoint: PersistenceFixtures.tripCheckpoint(
                id: checkpointID, tripPlanID: planID, activeTripID: initial.id, revisionID: revisionID, state: initial.state
            ),
            expectingPrevious: nil
        )

        let advanced = try initial.transitioning(to: .driving(legIndex: 0))
        let reusedIDCheckpoint = PersistenceFixtures.tripCheckpoint(
            id: checkpointID, // deliberately reuses the already-persisted checkpoint id
            tripPlanID: planID, activeTripID: advanced.id, revisionID: revisionID, state: advanced.state
        )

        await #expect(throws: PersistenceError.invalidRecord("TripCheckpointRecord \(checkpointID.rawValue) already exists")) {
            try await store.recordTransition(advanced, checkpoint: reusedIDCheckpoint, expectingPrevious: initial)
        }

        // The trip must still read `.preparing`: the duplicate-checkpoint
        // guard ran before the trip's `.driving` update was ever staged.
        #expect(try await store.fetch(id: initial.id)?.state == .preparing)
    }

    /// Direct proof for the stop-hook finding this fixes (Codex stop-hook
    /// review, Slice 10, round 3): "a failed checkpoint save leaves the
    /// transition unrecoverable by retry." Simulates that exact prior
    /// state — the trip half already durably transitioned, the checkpoint
    /// half never written — via a plain `save(_:)` (standing in for a first
    /// `recordTransition` call whose trip save committed but whose
    /// checkpoint save then failed and was rolled back). Retrying with the
    /// ORIGINAL `expectingPrevious` (the trip's state *before* the
    /// transition, exactly what a real caller would still be holding) must
    /// succeed rather than being rejected as stale.
    @Test func retryingAfterOnlyTheTripHalfPersistedCompletesTheCheckpointWrite() async throws {
        let store = PersistenceStore(modelContainer: try PersistenceContainerFactory.makeContainer(inMemory: true))
        let planID = TripPlanID()
        let revisionID = TripPlanRevisionID()
        let initial = try PersistenceFixtures.activeTrip(
            tripPlanID: planID, revisionID: revisionID, state: .preparing, totalLegCount: 1
        )
        let transitioned = try initial.transitioning(to: .driving(legIndex: 0))
        // Persist `transitioned` — NOT `initial` — so the persisted trip
        // genuinely equals `trip` (not `expectingPrevious`) before the
        // retry below, which is the only way this test can exercise the
        // new `persistedPrevious == trip` guard branch rather than passing
        // vacuously through the pre-existing `persistedPrevious ==
        // expectingPrevious` branch (Codex stop-hook review, Slice 10,
        // round 3 — an earlier version of this test persisted `initial`
        // here, which made it pass without proving anything about the fix).
        try await store.save(transitioned)

        let checkpoint = PersistenceFixtures.tripCheckpoint(
            tripPlanID: planID, activeTripID: transitioned.id, revisionID: revisionID, state: transitioned.state
        )

        try await store.recordTransition(transitioned, checkpoint: checkpoint, expectingPrevious: initial)

        #expect(try await store.fetch(id: initial.id) == transitioned)
        #expect(try await store.fetchLatest(forPlan: planID) == checkpoint)
    }

    /// Companion proof for the checkpoint half of the same idempotent-retry
    /// rule: retrying a call that fully succeeded (both halves already
    /// durable — e.g. the process was interrupted after a successful
    /// checkpoint `save()` but before that success reached the caller) must
    /// also succeed as a no-op, not fail or duplicate the checkpoint.
    @Test func retryingAfterBothHalvesAlreadyPersistedSucceedsAsANoOp() async throws {
        let store = PersistenceStore(modelContainer: try PersistenceContainerFactory.makeContainer(inMemory: true))
        let planID = TripPlanID()
        let revisionID = TripPlanRevisionID()
        let initial = try PersistenceFixtures.activeTrip(
            tripPlanID: planID, revisionID: revisionID, state: .preparing, totalLegCount: 1
        )
        let checkpoint = PersistenceFixtures.tripCheckpoint(
            tripPlanID: planID, activeTripID: initial.id, revisionID: revisionID, state: initial.state
        )
        try await store.recordTransition(initial, checkpoint: checkpoint, expectingPrevious: nil)

        try await store.recordTransition(initial, checkpoint: checkpoint, expectingPrevious: nil)

        #expect(try await store.fetch(id: initial.id) == initial)
        #expect(try await store.fetchAll(forPlan: planID).count == 1)
    }

    /// Direct proof for the Medium finding a fresh review raised against
    /// the round-3 fix (Codex stop-hook review, Slice 10, round 4): trip-
    /// VALUE equality alone cannot tell "a genuine retry of this call" apart
    /// from "a different, independent caller that computed an equal target
    /// trip from the same starting point but built its own distinct
    /// `TripCheckpoint`." Only the FIRST caller's checkpoint may land; the
    /// second must be rejected as a real conflict, never silently accepted
    /// as a second checkpoint for the same logical transition.
    @Test func differentCheckpointsForTheSameTargetTripAreRejectedAsAConflictNotARetry() async throws {
        let store = PersistenceStore(modelContainer: try PersistenceContainerFactory.makeContainer(inMemory: true))
        let planID = TripPlanID()
        let revisionID = TripPlanRevisionID()
        let initial = try PersistenceFixtures.activeTrip(
            tripPlanID: planID, revisionID: revisionID, state: .preparing, totalLegCount: 1
        )
        try await store.save(initial)

        let target = try initial.transitioning(to: .driving(legIndex: 0))
        let firstCallerCheckpoint = PersistenceFixtures.tripCheckpoint(
            tripPlanID: planID, activeTripID: target.id, revisionID: revisionID, state: target.state,
            recordedAt: Date(timeIntervalSince1970: 1_700_000_300)
        )
        try await store.recordTransition(target, checkpoint: firstCallerCheckpoint, expectingPrevious: initial)

        let secondCallerCheckpoint = PersistenceFixtures.tripCheckpoint(
            tripPlanID: planID, activeTripID: target.id, revisionID: revisionID, state: target.state,
            recordedAt: Date(timeIntervalSince1970: 1_700_000_400)
        )

        await #expect(throws: ActiveTripTransitionError.staleActiveTrip) {
            try await store.recordTransition(target, checkpoint: secondCallerCheckpoint, expectingPrevious: initial)
        }

        // Exactly the first caller's checkpoint exists — never a second one
        // recording the same transition.
        #expect(try await store.fetchAll(forPlan: planID).count == 1)
        #expect(try await store.fetchLatest(forPlan: planID) == firstCallerCheckpoint)
    }

    /// Direct proof for the Medium finding a fresh review raised against
    /// the round-4 fix (Codex stop-hook review, Slice 10, round 6): the
    /// conflict check previously picked "the plan's most-recently-recorded
    /// checkpoint" by sorting on `recordedAt` — a caller-supplied timestamp
    /// with no monotonicity guarantee. An OLDER, unrelated checkpoint that
    /// happens to carry a LATER `recordedAt` than the one actually recorded
    /// for the current transition would be selected instead, hiding the
    /// real conflicting checkpoint and letting a second, genuinely
    /// conflicting caller's write through. This seeds exactly that
    /// adversarial ordering — an earlier `.preparing` checkpoint stamped
    /// far in the future relative to the `.driving(0)` transition's own
    /// checkpoints — and asserts the conflict is still caught correctly.
    @Test func conflictDetectionIsUnaffectedByNonMonotonicCheckpointTimestamps() async throws {
        let store = PersistenceStore(modelContainer: try PersistenceContainerFactory.makeContainer(inMemory: true))
        let planID = TripPlanID()
        let revisionID = TripPlanRevisionID()
        let initial = try PersistenceFixtures.activeTrip(
            tripPlanID: planID, revisionID: revisionID, state: .preparing, totalLegCount: 1
        )
        let preparingCheckpoint = PersistenceFixtures.tripCheckpoint(
            tripPlanID: planID, activeTripID: initial.id, revisionID: revisionID, state: .preparing,
            recordedAt: Date(timeIntervalSince1970: 1_700_099_999) // deliberately far LATER
        )
        try await store.recordTransition(initial, checkpoint: preparingCheckpoint, expectingPrevious: nil)

        let target = try initial.transitioning(to: .driving(legIndex: 0))
        let firstCallerCheckpoint = PersistenceFixtures.tripCheckpoint(
            tripPlanID: planID, activeTripID: target.id, revisionID: revisionID, state: target.state,
            recordedAt: Date(timeIntervalSince1970: 1_700_000_100) // earlier than preparingCheckpoint
        )
        try await store.recordTransition(target, checkpoint: firstCallerCheckpoint, expectingPrevious: initial)

        let secondCallerCheckpoint = PersistenceFixtures.tripCheckpoint(
            tripPlanID: planID, activeTripID: target.id, revisionID: revisionID, state: target.state,
            recordedAt: Date(timeIntervalSince1970: 1_700_000_200)
        )

        await #expect(throws: ActiveTripTransitionError.staleActiveTrip) {
            try await store.recordTransition(target, checkpoint: secondCallerCheckpoint, expectingPrevious: initial)
        }

        #expect(try await store.fetchAll(forPlan: planID).count == 2)
    }

    /// Direct proof for the other Medium finding from the same round 6
    /// review: `checkpoint` must actually describe `trip`, or a caller bug
    /// could persist an internally incoherent trip/checkpoint pair.
    @Test func mismatchedCheckpointIsRejectedBeforeAnyWrite() async throws {
        let store = PersistenceStore(modelContainer: try PersistenceContainerFactory.makeContainer(inMemory: true))
        let planID = TripPlanID()
        let revisionID = TripPlanRevisionID()
        let trip = try PersistenceFixtures.activeTrip(
            tripPlanID: planID, revisionID: revisionID, state: .driving(legIndex: 0), totalLegCount: 1
        )
        // `state` disagrees with `trip.state` (`.preparing` vs. `.driving`).
        let mismatchedCheckpoint = PersistenceFixtures.tripCheckpoint(
            tripPlanID: planID, activeTripID: trip.id, revisionID: revisionID, state: .preparing
        )

        await #expect(throws: PersistenceError.self) {
            try await store.recordTransition(trip, checkpoint: mismatchedCheckpoint, expectingPrevious: nil)
        }

        #expect(try await store.fetch(id: trip.id) == nil)
        #expect(try await store.fetchAll(forPlan: planID).isEmpty)
    }

    /// Direct proof for the round 6 review's Low finding: the retry-finish
    /// branch must reject a checkpoint id already used by an unrelated,
    /// different-state checkpoint from earlier in the plan's history, not
    /// only ids reused within the exact same transition attempt. Without
    /// this, the retry branch could insert a second `TripCheckpointRecord`
    /// row sharing an id with an older, unrelated one.
    @Test func retryPathRejectsACheckpointIDReusedFromAnUnrelatedTransition() async throws {
        let store = PersistenceStore(modelContainer: try PersistenceContainerFactory.makeContainer(inMemory: true))
        let planID = TripPlanID()
        let revisionID = TripPlanRevisionID()
        let checkpointID = TripCheckpointID()
        let initial = try PersistenceFixtures.activeTrip(
            tripPlanID: planID, revisionID: revisionID, state: .preparing, totalLegCount: 2
        )
        try await store.recordTransition(
            initial,
            checkpoint: PersistenceFixtures.tripCheckpoint(
                id: checkpointID, tripPlanID: planID, activeTripID: initial.id, revisionID: revisionID, state: .preparing
            ),
            expectingPrevious: nil
        )

        // Simulate a checkpoint-save failure for a SECOND, later transition:
        // its trip half committed, but no checkpoint records it yet.
        let target = try initial.transitioning(to: .driving(legIndex: 0))
        try await store.save(target)
        let reusedIDCheckpoint = PersistenceFixtures.tripCheckpoint(
            id: checkpointID, // reuses the FIRST transition's checkpoint id — a caller bug
            tripPlanID: planID, activeTripID: target.id, revisionID: revisionID, state: target.state
        )

        await #expect(throws: PersistenceError.invalidRecord("TripCheckpointRecord \(checkpointID.rawValue) already exists")) {
            try await store.recordTransition(target, checkpoint: reusedIDCheckpoint, expectingPrevious: initial)
        }

        #expect(try await store.fetchAll(forPlan: planID).count == 1)
    }

    /// Direct proof for the round 7 review's Medium finding: the duplicate-
    /// checkpoint-id check must be global, not scoped to the target plan.
    /// `TripCheckpointRecord.id` is meant to be a globally unique identity
    /// (matching the ordinary `save(_:)` checkpoint repository's own
    /// lookup) — an earlier version of this check reused the plan-scoped
    /// scan added for retry/conflict classification, which could only see
    /// checkpoints belonging to the SAME plan and let an id reused across
    /// two DIFFERENT plans go undetected.
    @Test func checkpointIDReusedAcrossDifferentPlansIsRejected() async throws {
        let store = PersistenceStore(modelContainer: try PersistenceContainerFactory.makeContainer(inMemory: true))
        let checkpointID = TripCheckpointID()
        let planA = TripPlanID()
        let revisionA = TripPlanRevisionID()
        let tripA = try PersistenceFixtures.activeTrip(
            tripPlanID: planA, revisionID: revisionA, state: .driving(legIndex: 0), totalLegCount: 1
        )
        try await store.recordTransition(
            tripA,
            checkpoint: PersistenceFixtures.tripCheckpoint(
                id: checkpointID, tripPlanID: planA, activeTripID: tripA.id, revisionID: revisionA, state: tripA.state
            ),
            expectingPrevious: nil
        )

        let planB = TripPlanID()
        let revisionB = TripPlanRevisionID()
        let tripB = try PersistenceFixtures.activeTrip(
            tripPlanID: planB, revisionID: revisionB, state: .driving(legIndex: 0), totalLegCount: 1
        )
        let crossPlanCheckpoint = PersistenceFixtures.tripCheckpoint(
            id: checkpointID, // reuses plan A's checkpoint id, in an unrelated plan B
            tripPlanID: planB, activeTripID: tripB.id, revisionID: revisionB, state: tripB.state
        )

        await #expect(throws: PersistenceError.invalidRecord("TripCheckpointRecord \(checkpointID.rawValue) already exists")) {
            try await store.recordTransition(tripB, checkpoint: crossPlanCheckpoint, expectingPrevious: nil)
        }

        #expect(try await store.fetch(id: tripB.id) == nil)
        #expect(try await store.fetchAll(forPlan: planB).isEmpty)
    }
}
