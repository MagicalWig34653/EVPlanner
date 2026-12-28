import EVCore
import EVDomain
import Foundation
import Testing
@testable import EVPersistence

// See CloudKitSchemaLintTests.swift's `.serialized` comment for why every
// suite in this target uses it.
@Suite("TripCheckpoint persistence roundtrip", .serialized)
struct TripCheckpointRoundtripTests {
    @Test func saveThenFetchLatestReturnsEqualValue() async throws {
        let store = PersistenceStore(modelContainer: try PersistenceContainerFactory.makeContainer(inMemory: true))
        let planID = TripPlanID()
        let checkpoint = PersistenceFixtures.tripCheckpoint(
            tripPlanID: planID,
            activeTripID: ActiveTripID(),
            revisionID: TripPlanRevisionID()
        )

        try await store.save(checkpoint)
        let fetched = try await store.fetchLatest(forPlan: planID)

        #expect(fetched == checkpoint)
    }

    @Test func fetchLatestReturnsTheMostRecentlyRecordedCheckpoint() async throws {
        let store = PersistenceStore(modelContainer: try PersistenceContainerFactory.makeContainer(inMemory: true))
        let planID = TripPlanID()
        let activeTripID = ActiveTripID()
        let revisionID = TripPlanRevisionID()
        let earlier = PersistenceFixtures.tripCheckpoint(
            tripPlanID: planID,
            activeTripID: activeTripID,
            revisionID: revisionID,
            state: .preparing,
            recordedAt: Date(timeIntervalSince1970: 1_700_000_000)
        )
        let later = PersistenceFixtures.tripCheckpoint(
            tripPlanID: planID,
            activeTripID: activeTripID,
            revisionID: revisionID,
            state: .driving(legIndex: 0),
            recordedAt: Date(timeIntervalSince1970: 1_700_000_500)
        )

        // Insert out of chronological order to prove the result is
        // determined by `recordedAt`, not insertion order.
        try await store.save(later)
        try await store.save(earlier)

        let fetched = try await store.fetchLatest(forPlan: planID)

        #expect(fetched == later)
    }

    @Test func fetchAllReturnsEveryCheckpointForThePlanInChronologicalOrder() async throws {
        let store = PersistenceStore(modelContainer: try PersistenceContainerFactory.makeContainer(inMemory: true))
        let planID = TripPlanID()
        let activeTripID = ActiveTripID()
        let revisionID = TripPlanRevisionID()
        let first = PersistenceFixtures.tripCheckpoint(
            tripPlanID: planID,
            activeTripID: activeTripID,
            revisionID: revisionID,
            state: .preparing,
            recordedAt: Date(timeIntervalSince1970: 1_700_000_000)
        )
        let second = PersistenceFixtures.tripCheckpoint(
            tripPlanID: planID,
            activeTripID: activeTripID,
            revisionID: revisionID,
            state: .driving(legIndex: 0),
            recordedAt: Date(timeIntervalSince1970: 1_700_000_500)
        )
        try await store.save(second)
        try await store.save(first)

        let all = try await store.fetchAll(forPlan: planID)

        #expect(all == [first, second])
    }

    // Regression test for the same Codex finding class as
    // TripPlanRevisionRoundtripTests.appendingADuplicateRevisionIDThrows...:
    // save() inserted unconditionally, so a duplicate id could silently
    // coexist as a second record.
    @Test func savingADuplicateCheckpointIDThrowsRatherThanCoexisting() async throws {
        let store = PersistenceStore(modelContainer: try PersistenceContainerFactory.makeContainer(inMemory: true))
        let planID = TripPlanID()
        let checkpointID = TripCheckpointID()
        let first = PersistenceFixtures.tripCheckpoint(
            id: checkpointID,
            tripPlanID: planID,
            activeTripID: ActiveTripID(),
            revisionID: TripPlanRevisionID()
        )
        try await store.save(first)

        do {
            try await store.save(first)
            Issue.record("Expected save to throw for a duplicate id")
        } catch is PersistenceError {
            // expected
        }

        let all = try await store.fetchAll(forPlan: planID)
        #expect(all.count == 1)
    }

    @Test func fetchLatestOnlyConsidersCheckpointsForTheRequestedPlan() async throws {
        let store = PersistenceStore(modelContainer: try PersistenceContainerFactory.makeContainer(inMemory: true))
        let planA = TripPlanID()
        let planB = TripPlanID()
        try await store.save(PersistenceFixtures.tripCheckpoint(
            tripPlanID: planA,
            activeTripID: ActiveTripID(),
            revisionID: TripPlanRevisionID()
        ))

        #expect(try await store.fetchLatest(forPlan: planB) == nil)
    }
}
