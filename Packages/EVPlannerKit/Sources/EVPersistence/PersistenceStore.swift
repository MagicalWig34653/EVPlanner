import EVApplication
import EVCore
import EVDomain
import Foundation
import SwiftData

/// The single persistence boundary for this module — one `@ModelActor`
/// implementing every repository port `EVApplication` declares, backed by
/// the shared two-store container (`PersistenceContainerFactory`). SwiftData
/// routes each `@Model` type in the combined schema to whichever
/// configuration's sub-schema declared it (`SyncedStore` vs `LocalStore`)
/// transparently through the one `ModelContext` this actor owns — there is no
/// concurrency benefit to splitting this into one actor per aggregate today,
/// so it isn't (YAGNI); a future slice can split it if a real contention
/// problem ever appears.
@ModelActor
public actor PersistenceStore {}

// MARK: - VehicleProfileRepository

extension PersistenceStore: VehicleProfileRepository {
    public func save(_ profile: VehicleProfile) async throws {
        let targetID = profile.id.rawValue
        let descriptor = FetchDescriptor<VehicleProfileRecord>(predicate: #Predicate { $0.id == targetID })
        if let existing = try modelContext.fetch(descriptor).first {
            try existing.update(from: profile)
        } else {
            modelContext.insert(try VehicleProfileRecord.makeRecord(from: profile))
        }
        try modelContext.save()
    }

    public func fetch(id: VehicleProfileID) async throws -> VehicleProfile? {
        let targetID = id.rawValue
        let descriptor = FetchDescriptor<VehicleProfileRecord>(predicate: #Predicate { $0.id == targetID })
        guard let record = try modelContext.fetch(descriptor).first else { return nil }
        return try record.toDomain()
    }

    public func fetchAll() async throws -> [VehicleProfile] {
        try modelContext.fetch(FetchDescriptor<VehicleProfileRecord>()).map { try $0.toDomain() }
    }

    public func delete(id: VehicleProfileID) async throws {
        let targetID = id.rawValue
        let descriptor = FetchDescriptor<VehicleProfileRecord>(predicate: #Predicate { $0.id == targetID })
        guard let record = try modelContext.fetch(descriptor).first else { return }
        modelContext.delete(record)
        try modelContext.save()
    }
}

// MARK: - TripPlanRepository

extension PersistenceStore: TripPlanRepository {
    public func savePlan(_ plan: TripPlan) async throws {
        let targetID = plan.id.rawValue
        let descriptor = FetchDescriptor<TripPlanRecord>(predicate: #Predicate { $0.id == targetID })
        if let existing = try modelContext.fetch(descriptor).first {
            existing.update(from: plan)
        } else {
            modelContext.insert(TripPlanRecord.makeRecord(from: plan))
        }
        try modelContext.save()
    }

    public func fetchPlan(id: TripPlanID) async throws -> TripPlan? {
        let targetID = id.rawValue
        let descriptor = FetchDescriptor<TripPlanRecord>(predicate: #Predicate { $0.id == targetID })
        guard let record = try modelContext.fetch(descriptor).first else { return nil }
        return try record.toDomain()
    }

    public func fetchAllPlans() async throws -> [TripPlan] {
        try modelContext.fetch(FetchDescriptor<TripPlanRecord>()).map { try $0.toDomain() }
    }

    public func deletePlan(id: TripPlanID) async throws {
        let targetID = id.rawValue
        let descriptor = FetchDescriptor<TripPlanRecord>(predicate: #Predicate { $0.id == targetID })
        guard let record = try modelContext.fetch(descriptor).first else { return }
        modelContext.delete(record)
        try modelContext.save()
    }

    /// Always inserts — never looks up an existing revision to update
    /// (ADR-0006: revisions are immutable and append-only; a caller trying to
    /// "edit" one is a bug at a higher layer, not something this method
    /// should accommodate). Rejects a duplicate `id` outright rather than
    /// inserting a second, possibly-divergent record under the same identity
    /// — SwiftData enforces no uniqueness constraint on `id` (CloudKit has
    /// none), so without this check two records could silently coexist under
    /// one revision identity, making `fetchRevision(id:)` ambiguous (a Codex
    /// review of an earlier version of this method found this gap).
    public func appendRevision(_ revision: TripPlanRevision) async throws {
        let targetID = revision.id.rawValue
        let descriptor = FetchDescriptor<TripPlanRevisionRecord>(predicate: #Predicate { $0.id == targetID })
        guard try modelContext.fetch(descriptor).isEmpty else {
            throw PersistenceError.invalidRecord("TripPlanRevisionRecord \(targetID) already exists — revisions are append-only (ADR-0006)")
        }
        modelContext.insert(try TripPlanRevisionRecord.makeRecord(from: revision))
        try modelContext.save()
    }

    public func fetchRevision(id: TripPlanRevisionID) async throws -> TripPlanRevision? {
        let targetID = id.rawValue
        let descriptor = FetchDescriptor<TripPlanRevisionRecord>(predicate: #Predicate { $0.id == targetID })
        guard let record = try modelContext.fetch(descriptor).first else { return nil }
        return try record.toDomain()
    }

    public func fetchRevisions(forPlan planID: TripPlanID) async throws -> [TripPlanRevision] {
        let targetPlanID = planID.rawValue
        let descriptor = FetchDescriptor<TripPlanRevisionRecord>(
            predicate: #Predicate { $0.planID == targetPlanID },
            sortBy: [SortDescriptor(\.revisionNumber, order: .forward)]
        )
        return try modelContext.fetch(descriptor).map { try $0.toDomain() }
    }
}

// MARK: - ActiveTripRepository

extension PersistenceStore: ActiveTripRepository {
    public func save(_ trip: ActiveTrip) async throws {
        let targetID = trip.id.rawValue
        let descriptor = FetchDescriptor<ActiveTripRecord>(predicate: #Predicate { $0.id == targetID })
        if let existing = try modelContext.fetch(descriptor).first {
            try existing.update(from: trip)
        } else {
            modelContext.insert(try ActiveTripRecord.makeRecord(from: trip))
        }
        try modelContext.save()
    }

    public func fetch(id: ActiveTripID) async throws -> ActiveTrip? {
        let targetID = id.rawValue
        let descriptor = FetchDescriptor<ActiveTripRecord>(predicate: #Predicate { $0.id == targetID })
        guard let record = try modelContext.fetch(descriptor).first else { return nil }
        return try record.toDomain()
    }

    public func fetchActiveTrip(forPlan planID: TripPlanID) async throws -> ActiveTrip? {
        let targetPlanID = planID.rawValue
        let descriptor = FetchDescriptor<ActiveTripRecord>(predicate: #Predicate { $0.tripPlanID == targetPlanID })
        guard let record = try modelContext.fetch(descriptor).first else { return nil }
        return try record.toDomain()
    }

    public func delete(id: ActiveTripID) async throws {
        let targetID = id.rawValue
        let descriptor = FetchDescriptor<ActiveTripRecord>(predicate: #Predicate { $0.id == targetID })
        guard let record = try modelContext.fetch(descriptor).first else { return }
        modelContext.delete(record)
        try modelContext.save()
    }
}

// MARK: - TripCheckpointRepository

extension PersistenceStore: TripCheckpointRepository {
    /// Always inserts — checkpoints, like revisions, are immutable once
    /// written; there is no "update a checkpoint" operation. Rejects a
    /// duplicate `id` for the same reason `appendRevision` does (see its
    /// doc comment): no SwiftData uniqueness constraint exists to catch a
    /// second record silently coexisting under one identity.
    public func save(_ checkpoint: TripCheckpoint) async throws {
        let targetID = checkpoint.id.rawValue
        let descriptor = FetchDescriptor<TripCheckpointRecord>(predicate: #Predicate { $0.id == targetID })
        guard try modelContext.fetch(descriptor).isEmpty else {
            throw PersistenceError.invalidRecord("TripCheckpointRecord \(targetID) already exists")
        }
        modelContext.insert(try TripCheckpointRecord.makeRecord(from: checkpoint))
        try modelContext.save()
    }

    public func fetchLatest(forPlan planID: TripPlanID) async throws -> TripCheckpoint? {
        let targetPlanID = planID.rawValue
        let descriptor = FetchDescriptor<TripCheckpointRecord>(
            predicate: #Predicate { $0.tripPlanID == targetPlanID },
            sortBy: [SortDescriptor(\.recordedAt, order: .reverse)]
        )
        guard let record = try modelContext.fetch(descriptor).first else { return nil }
        return try record.toDomain()
    }

    public func fetchAll(forPlan planID: TripPlanID) async throws -> [TripCheckpoint] {
        let targetPlanID = planID.rawValue
        let descriptor = FetchDescriptor<TripCheckpointRecord>(
            predicate: #Predicate { $0.tripPlanID == targetPlanID },
            sortBy: [SortDescriptor(\.recordedAt, order: .forward)]
        )
        return try modelContext.fetch(descriptor).map { try $0.toDomain() }
    }
}

// MARK: - ActiveTripTransitionRecording

extension PersistenceStore: ActiveTripTransitionRecording {
    /// Validates both the optimistic-concurrency check and the checkpoint
    /// pre-condition *before* writing anything, then commits the trip
    /// transition and its checkpoint as two explicitly-ordered separate
    /// saves — **not** one cross-store atomic transaction. That distinction
    /// matters and was previously overclaimed (Codex stop-hook review,
    /// Slice 10, round 2): `ActiveTripRecord` lives in `LocalStore` and
    /// `TripCheckpointRecord` lives in `SyncedStore`
    /// (`PersistenceContainerFactory.localRecordTypes`/`syncedRecordTypes`)
    /// — two distinct `ModelConfiguration`s, each independently pinnable to
    /// its own on-disk file. A single `modelContext.save()` call has no
    /// documented guarantee of committing two different `ModelConfiguration`
    /// stores as one indivisible cross-file transaction, so this method
    /// must not claim that it does.
    ///
    /// The trip save happens first, deliberately: `04-PERSISTENCE-AND-
    /// SYNC.md` scopes this app's resume guarantee to "resume on the SAME
    /// device," which reads only `ActiveTripRecord` — a crash or write
    /// failure after the trip save but before the checkpoint save below
    /// leaves that guarantee fully intact (the trip's own persisted `state`
    /// already reflects the transition). Only the synced `TripCheckpoint`
    /// projection would be momentarily behind in that case — at most one
    /// transition stale, never corrupted, and never silently lost, since
    /// the thrown error surfaces the gap to the caller rather than hiding
    /// it. Both pre-condition checks run before either save, so a caller
    /// error (a stale `expectingPrevious`, or a duplicate checkpoint ID)
    /// never leaves a half-applied write behind. If EITHER save fails, the
    /// change staged for it is rolled back (`modelContext.rollback()`)
    /// rather than left pending, via `updateOrInsertTripRecordAndSave`/
    /// `insertCheckpointRecordAndSave` below — otherwise a failed save
    /// could linger as an uncommitted change on this actor's long-lived
    /// `ModelContext` and be swept into some later, unrelated
    /// `modelContext.save()` call, silently becoming durable despite the
    /// error this method threw (Codex stop-hook review, Slice 10, rounds 2
    /// and 5 — round 2 fixed only the checkpoint save; round 5 found the
    /// trip save needed the identical treatment, since a failed-but-not-
    /// rolled-back trip mutation is indistinguishable from a durably
    /// committed one to the retry-identity check below, making that check
    /// unsound). Each rollback only discards changes staged since the
    /// *previous* successful `save()` on this context, so a rollback after
    /// the checkpoint save's failure cannot undo the trip save that already
    /// committed just before it.
    ///
    /// This method's own rollback discipline only guarantees that IT never
    /// leaves anything pending. It does **not** guarantee the shared
    /// `ModelContext` is otherwise clean on entry: `PersistenceStore`'s
    /// other repository methods (e.g. the plain `save(_:)` conformances
    /// above) stage-then-save without a matching rollback on failure, so a
    /// failure in one of THOSE could in principle leave its own pending
    /// change sitting on this actor's long-lived context, for a later,
    /// unrelated `save()` — including one inside this method — to sweep in
    /// (Codex stop-hook review, Slice 10, round 7, correcting an earlier,
    /// too-strong version of this comment). Extending the same rollback
    /// discipline to every repository method on this actor is a larger,
    /// separate hardening effort this fix does not attempt.
    ///
    /// Fetches the currently-persisted trip and requires it to equal
    /// `expectingPrevious` before applying anything — closing the race the
    /// original review found: two concurrent callers validating different
    /// transitions against the same starting trip could otherwise both
    /// reach this method, and whichever executes second would silently
    /// overwrite the first's already-durable write. This fetch-compare-write
    /// sequence is itself serialized because `PersistenceStore` is a single
    /// `@ModelActor` — the two calls cannot interleave with each other
    /// inside this method body (no `await` separates the fetch from the
    /// mutation below).
    ///
    /// `checkpoint` is required to actually describe `trip` — matching
    /// `tripPlanID`, `activeTripID` (`trip.id`), `revisionID`, and `state` —
    /// checked before anything else runs. Without this, a caller bug
    /// pairing a mismatched checkpoint with a trip could persist internally
    /// incoherent data (Codex stop-hook review, Slice 10, round 6).
    ///
    /// When the persisted trip does *not* equal `expectingPrevious`, it is
    /// not automatically rejected as stale — a second check decides whether
    /// this is a genuine conflict or a safe retry (Codex stop-hook review,
    /// Slice 10, round 4). An earlier version of this method accepted any
    /// call where `persistedPrevious == trip`, reasoning that a caller
    /// retrying its own prior attempt (after that attempt's checkpoint save
    /// failed) would see exactly that. A fresh review found this accepted
    /// too much: trip-VALUE equality alone cannot distinguish "the same
    /// caller retrying its own attempt" from "a different, genuinely
    /// concurrent caller that independently computed an equal target trip
    /// but built its own distinct `TripCheckpoint`" — the latter must still
    /// be rejected as a conflict, or two checkpoints could end up recording
    /// one logical transition. The fix used the *checkpoint*, not the trip,
    /// as the retry's identity token — but its first version picked "the
    /// plan's most-recently-recorded checkpoint" by sorting on
    /// `recordedAt`, a caller-supplied, non-monotonic timestamp with no
    /// uniqueness guarantee, which could pick the WRONG checkpoint and
    /// misclassify a genuine conflict as a safe retry (Codex stop-hook
    /// review, Slice 10, round 6). The current version drops "latest"
    /// entirely:
    /// - If a checkpoint with `checkpoint`'s own `id` already exists
    ///   (looked up globally, not scoped to this plan — see below) and
    ///   decodes to a value equal to `checkpoint`, this call already fully
    ///   succeeded — a no-op.
    /// - Else if one exists with that id but different content, the id was
    ///   reused for an unrelated checkpoint — a caller bug, reject with
    ///   `PersistenceError.invalidRecord`.
    /// - Else if any checkpoint recorded for `trip.tripPlanID` shares
    ///   `trip`'s `activeTripID`, `revisionID`, and `state`, some other,
    ///   already-completed call recorded this exact transition with a
    ///   different checkpoint — reject as `staleActiveTrip`, the
    ///   genuine-conflict case above.
    /// - Otherwise, the trip half is durable but no checkpoint recorded it
    ///   yet — safe to (re)attempt only the checkpoint write, exactly the
    ///   case a checkpoint-save failure leaves behind.
    ///
    /// **Known, accepted limitation** (Codex stop-hook review, Slice 10,
    /// round 7): if the ORIGINAL caller's checkpoint save is the specific
    /// operation that failed, and a second, genuinely independent caller
    /// then races in with an equal target trip and expectation but its own
    /// different checkpoint, that second caller's checkpoint has nothing
    /// yet to conflict with and is accepted — and the original caller's
    /// subsequent retry is then correctly rejected as a conflict against
    /// it (whichever checkpoint lands first for a given transition wins;
    /// no data is ever corrupted or silently duplicated, but the "original"
    /// caller can lose that race). Resolving this fully would need a
    /// persisted per-attempt identity independent of the checkpoint itself
    /// (e.g. an idempotency token durable across the failed save), which
    /// this slice does not add: `PersistenceStore` has exactly one real
    /// caller path in this app (the single `@MainActor`-serialized
    /// `ActiveTripModel`), so two genuinely independent, coincidentally
    /// equal-target callers cannot occur through any use case this
    /// codebase actually has today. This is documented rather than
    /// silently left unstated, per this project's discipline of never
    /// claiming a guarantee it cannot make true.
    public func recordTransition(_ trip: ActiveTrip, checkpoint: TripCheckpoint, expectingPrevious: ActiveTrip?) async throws {
        guard checkpoint.tripPlanID == trip.tripPlanID,
              checkpoint.activeTripID == trip.id,
              checkpoint.revisionID == trip.revisionID,
              checkpoint.state == trip.state
        else {
            throw PersistenceError.invalidRecord(
                "TripCheckpoint \(checkpoint.id.rawValue) does not describe the transition it was passed with (trip \(trip.id.rawValue), target state \(trip.state))"
            )
        }

        let tripTargetID = trip.id.rawValue
        let tripDescriptor = FetchDescriptor<ActiveTripRecord>(predicate: #Predicate { $0.id == tripTargetID })
        let existingTripRecord = try modelContext.fetch(tripDescriptor).first
        let persistedPrevious = try existingTripRecord?.toDomain()

        // Global — across every plan, not just this one — because
        // `TripCheckpointRecord.id` is meant to be a globally unique
        // identity (matching the ordinary `save(_:)` checkpoint
        // repository's own lookup, below). Scoping this lookup to the
        // current plan (an earlier version of this check did, to reuse the
        // plan-scoped scan below) would let a checkpoint id reused across
        // two DIFFERENT plans go undetected (Codex stop-hook review,
        // Slice 10, round 7).
        let checkpointTargetID = checkpoint.id.rawValue
        let checkpointByIDDescriptor = FetchDescriptor<TripCheckpointRecord>(predicate: #Predicate { $0.id == checkpointTargetID })
        let existingCheckpointByID = try modelContext.fetch(checkpointByIDDescriptor).first.map { try $0.toDomain() }

        guard persistedPrevious == expectingPrevious else {
            guard persistedPrevious == trip else {
                throw ActiveTripTransitionError.staleActiveTrip
            }

            if existingCheckpointByID == checkpoint {
                return // This exact call already fully succeeded.
            }
            guard existingCheckpointByID == nil else {
                throw PersistenceError.invalidRecord("TripCheckpointRecord \(checkpointTargetID) already exists")
            }

            // Plan-scoped, unlike the id lookup above: a transition's own
            // checkpoint history only ever lives within its own plan, so
            // detecting "some other checkpoint already recorded this exact
            // transition" is inherently a per-plan question.
            let planTargetID = trip.tripPlanID.rawValue
            let planCheckpointsDescriptor = FetchDescriptor<TripCheckpointRecord>(predicate: #Predicate { $0.tripPlanID == planTargetID })
            let planCheckpoints = try modelContext.fetch(planCheckpointsDescriptor).map { try $0.toDomain() }
            guard !planCheckpoints.contains(where: {
                $0.activeTripID == trip.id && $0.revisionID == trip.revisionID && $0.state == trip.state
            }) else {
                // Some other, already-completed call recorded this exact
                // transition with a different checkpoint.
                throw ActiveTripTransitionError.staleActiveTrip
            }

            try insertCheckpointRecordAndSave(checkpoint)
            return
        }

        guard existingCheckpointByID == nil else {
            throw PersistenceError.invalidRecord("TripCheckpointRecord \(checkpointTargetID) already exists")
        }

        try updateOrInsertTripRecordAndSave(trip, existing: existingTripRecord)
        try insertCheckpointRecordAndSave(checkpoint)
    }

    /// Updates (or inserts) an `ActiveTripRecord` and saves it, rolling back
    /// on failure — the trip-side counterpart to
    /// `insertCheckpointRecordAndSave`'s rollback, added after a further
    /// review found the retry-identity check below only trusted the
    /// checkpoint save to leave a clean context on failure, not this save
    /// (Codex stop-hook review, Slice 10, round 5). Without this, a failed
    /// trip save could leave its mutation staged as an uncommitted pending
    /// change on this actor's long-lived `ModelContext`. Two different kinds
    /// of harm follow from that: first, the same class of leak
    /// `insertCheckpointRecordAndSave` already guards against (an unrelated
    /// later `save()` on this actor could sweep the pending mutation in and
    /// make it durable despite this method having thrown). Second, and more
    /// subtly, it makes the retry-identity check above unsound: that check
    /// treats `persistedPrevious == trip` as proof the trip was *durably*
    /// committed by an earlier call, but a `fetch` can surface a pending,
    /// not-yet-saved mutation just as readily as a committed one — so a
    /// merely-staged-but-never-saved trip from a previous failed attempt
    /// could be mistaken for a completed retry target. Rolling back here
    /// guarantees this METHOD never returns (successfully or by throwing)
    /// with anything left pending from ITS OWN mutation. It does not, by
    /// itself, guarantee every fetch on this actor only ever observes
    /// durable state in general — see `recordTransition`'s own doc comment
    /// for the narrower, corrected version of that claim (Codex stop-hook
    /// review, Slice 10, round 7).
    private func updateOrInsertTripRecordAndSave(_ trip: ActiveTrip, existing: ActiveTripRecord?) throws {
        do {
            if let existing {
                try existing.update(from: trip)
            } else {
                modelContext.insert(try ActiveTripRecord.makeRecord(from: trip))
            }
            try modelContext.save()
        } catch {
            modelContext.rollback()
            throw error
        }
    }

    /// Inserts and saves a `TripCheckpointRecord`, rolling back the insert
    /// if the save throws — otherwise a failed checkpoint could linger as
    /// an uncommitted change and be swept into some later, unrelated
    /// `modelContext.save()` call on this same actor, silently becoming
    /// durable despite the error this method threw (Codex stop-hook
    /// review, Slice 10, round 2). `rollback()` only discards changes
    /// staged since the caller's already-committed trip save, so it cannot
    /// undo that.
    private func insertCheckpointRecordAndSave(_ checkpoint: TripCheckpoint) throws {
        modelContext.insert(try TripCheckpointRecord.makeRecord(from: checkpoint))
        do {
            try modelContext.save()
        } catch {
            modelContext.rollback()
            throw error
        }
    }
}

// MARK: - ChargingStationCachePort

extension PersistenceStore: ChargingStationCachePort {
    public func store(_ entries: [CachedChargingStation]) async throws {
        for entry in entries {
            guard let upstreamStationID = entry.station.observations.first?.upstreamStationID else {
                throw PersistenceError.invalidRecord(
                    "CachedChargingStation has no observations to derive upstreamStationID from"
                )
            }
            let targetID = upstreamStationID
            let descriptor = FetchDescriptor<ChargingStationCacheRecord>(
                predicate: #Predicate { $0.upstreamStationID == targetID }
            )
            if let existing = try modelContext.fetch(descriptor).first {
                try existing.update(from: entry)
            } else {
                modelContext.insert(try ChargingStationCacheRecord.makeRecord(from: entry))
            }
        }
        try modelContext.save()
    }

    public func fetch(
        upstreamIDs: [String],
        asOf now: Date
    ) async throws -> [CachedChargingStation] {
        let targetIDs = upstreamIDs
        let asOf = now
        let descriptor = FetchDescriptor<ChargingStationCacheRecord>(
            predicate: #Predicate {
                targetIDs.contains($0.upstreamStationID) && $0.expiresAt > asOf
            }
        )
        return try modelContext.fetch(descriptor).map { try $0.toDomain() }
    }

    public func fetch(
        near coordinate: Coordinate,
        radius: Distance,
        asOf now: Date
    ) async throws -> [CachedChargingStation] {
        let asOf = now
        let descriptor = FetchDescriptor<ChargingStationCacheRecord>(
            predicate: #Predicate { $0.expiresAt > asOf }
        )
        // Full LocalStore scan by design: this schema has no spatial index,
        // and one is not warranted at the project's current data volume. A
        // future slice can add one if profiling shows a real need (YAGNI).
        return try modelContext.fetch(descriptor)
            .map { try $0.toDomain() }
            .filter { $0.station.coordinate.greatCircleDistance(to: coordinate) <= radius }
    }

    public func deleteExpired(asOf now: Date) async throws {
        let asOf = now
        let descriptor = FetchDescriptor<ChargingStationCacheRecord>(
            predicate: #Predicate { $0.expiresAt <= asOf }
        )
        for record in try modelContext.fetch(descriptor) {
            modelContext.delete(record)
        }
        try modelContext.save()
    }

    public func deleteAll() async throws {
        for record in try modelContext.fetch(FetchDescriptor<ChargingStationCacheRecord>()) {
            modelContext.delete(record)
        }
        try modelContext.save()
    }
}

// MARK: - PersonalTariffRepository

extension PersistenceStore: PersonalTariffRepository {
    public func save(_ tariff: PersonalTariff) async throws {
        let targetID = tariff.id.rawValue
        let descriptor = FetchDescriptor<PersonalTariffRecord>(predicate: #Predicate { $0.id == targetID })
        if let existing = try modelContext.fetch(descriptor).first {
            try existing.update(from: tariff)
        } else {
            modelContext.insert(try PersonalTariffRecord.makeRecord(from: tariff))
        }
        try modelContext.save()
    }

    public func fetch(id: PersonalTariffID) async throws -> PersonalTariff? {
        let targetID = id.rawValue
        let descriptor = FetchDescriptor<PersonalTariffRecord>(predicate: #Predicate { $0.id == targetID })
        guard let record = try modelContext.fetch(descriptor).first else { return nil }
        return try record.toDomain()
    }

    public func fetchAll() async throws -> [PersonalTariff] {
        try modelContext.fetch(FetchDescriptor<PersonalTariffRecord>()).map { try $0.toDomain() }
    }

    public func delete(id: PersonalTariffID) async throws {
        let targetID = id.rawValue
        let descriptor = FetchDescriptor<PersonalTariffRecord>(predicate: #Predicate { $0.id == targetID })
        guard let record = try modelContext.fetch(descriptor).first else { return }
        modelContext.delete(record)
        try modelContext.save()
    }
}

// MARK: - CountryChargingPolicyRepository

extension PersistenceStore: CountryChargingPolicyRepository {
    public func save(_ policy: CountryChargingPolicy) async throws {
        let targetID = policy.id.rawValue
        let descriptor = FetchDescriptor<CountryChargingPolicyRecord>(predicate: #Predicate { $0.id == targetID })
        if let existing = try modelContext.fetch(descriptor).first {
            try existing.update(from: policy)
        } else {
            modelContext.insert(try CountryChargingPolicyRecord.makeRecord(from: policy))
        }
        try modelContext.save()
    }

    public func fetch(id: CountryChargingPolicyID) async throws -> CountryChargingPolicy? {
        let targetID = id.rawValue
        let descriptor = FetchDescriptor<CountryChargingPolicyRecord>(predicate: #Predicate { $0.id == targetID })
        guard let record = try modelContext.fetch(descriptor).first else { return nil }
        return try record.toDomain()
    }

    public func fetchAll() async throws -> [CountryChargingPolicy] {
        try modelContext.fetch(FetchDescriptor<CountryChargingPolicyRecord>()).map { try $0.toDomain() }
    }

    public func delete(id: CountryChargingPolicyID) async throws {
        let targetID = id.rawValue
        let descriptor = FetchDescriptor<CountryChargingPolicyRecord>(predicate: #Predicate { $0.id == targetID })
        guard let record = try modelContext.fetch(descriptor).first else { return }
        modelContext.delete(record)
        try modelContext.save()
    }
}

// MARK: - UserPreferencesRepository

extension PersistenceStore: UserPreferencesRepository {
    public func fetchPreferences() async throws -> UserPreferences {
        let targetID = UserPreferencesRecord.singletonID
        let descriptor = FetchDescriptor<UserPreferencesRecord>(predicate: #Predicate { $0.id == targetID })
        let matches = try modelContext.fetch(descriptor)
        switch try reconcileDuplicateUserPreferences(matches) {
        case let .canonical(record):
            return try record.toDomain()
        case .noRowsExist:
            return UserPreferences()
        case let .onlyUndecodableRowsExist(schemaVersion):
            // A row exists but this build cannot read it (see
            // `reconcileDuplicateUserPreferences`'s doc comment on why it is
            // never deleted). Throwing, not silently returning
            // `UserPreferences()` defaults, is the honest answer: real,
            // unreadable data exists, and hiding that would be exactly the
            // "never silently invent" case `CLAUDE.md` forbids elsewhere.
            throw PersistenceError.unknownSchemaVersion(schemaVersion)
        }
    }

    public func save(_ preferences: UserPreferences) async throws {
        let targetID = UserPreferencesRecord.singletonID
        let descriptor = FetchDescriptor<UserPreferencesRecord>(predicate: #Predicate { $0.id == targetID })
        let matches = try modelContext.fetch(descriptor)
        switch try reconcileDuplicateUserPreferences(matches) {
        case let .canonical(record):
            try record.update(from: preferences)
        case .noRowsExist, .onlyUndecodableRowsExist:
            // Unlike `fetchPreferences()`, a save should still succeed even
            // when only a schema-mismatched row exists: refusing to save a
            // settings change just because an unrelated, unreadable row
            // happens to be present would make the app unusable in exactly
            // the rollback/mixed-fleet scenario reconciliation exists to
            // survive. Insert this build's own row alongside the untouched
            // foreign one rather than overwriting or deleting it.
            modelContext.insert(try UserPreferencesRecord.makeRecord(from: preferences))
        }
        try modelContext.save()
    }

    /// `UserPreferencesRecord.id` has no uniqueness constraint (CloudKit
    /// forbids one — see the record's own doc comment), so a future
    /// multi-device CloudKit merge could leave more than one row claiming
    /// `singletonID`. Rather than let `.first` pick between them by
    /// `FetchDescriptor`'s unspecified ordering (nondeterministic, and
    /// capable of making settings appear to "oscillate" between two values
    /// across launches), every read and write path routes through here.
    ///
    /// **Never deletes a row this build cannot decode.** An earlier version
    /// of this method preferred *reading* a current-schema row over a
    /// schema-mismatched one, which is correct, but then also physically
    /// deleted every non-canonical row, including ones this build simply
    /// doesn't understand — and a schema-mismatched row is not necessarily
    /// corrupt: it can equally be legitimate, *newer* data written by a
    /// newer app version, made visible to this older build by an app
    /// rollback or a still-upgrading multi-device fleet. Deleting that row
    /// would permanently destroy it the moment this older build happened to
    /// read or write preferences at all (stop-time review finding).
    /// Reconciliation therefore only ever compares and dedupes among rows
    /// sharing this build's own `currentSchemaVersion`; every other row is
    /// left untouched, for some future build that does understand it to
    /// deal with.
    ///
    /// `.canonical`/`.noRowsExist`/`.onlyUndecodableRowsExist` distinguish
    /// "found something to read," "genuinely nothing has ever been saved,"
    /// and "something exists but this build cannot read it" — `save()` and
    /// `fetchPreferences()` deliberately react to that last case
    /// differently (see their own doc comments), so this returns the
    /// distinction rather than collapsing it into a single `nil`/thrown
    /// error.
    private enum ReconciliationResult {
        case canonical(UserPreferencesRecord)
        case noRowsExist
        case onlyUndecodableRowsExist(schemaVersion: Int)
    }

    private func reconcileDuplicateUserPreferences(_ records: [UserPreferencesRecord]) throws -> ReconciliationResult {
        guard !records.isEmpty else { return .noRowsExist }
        let decodable = records.filter { $0.schemaVersion == UserPreferencesRecord.currentSchemaVersion }
        guard let canonical = decodable.max(by: { !$0.isPreferred(over: $1) }) else {
            return .onlyUndecodableRowsExist(schemaVersion: records[0].schemaVersion)
        }
        let duplicates = decodable.filter { $0 !== canonical }
        guard !duplicates.isEmpty else { return .canonical(canonical) }
        for duplicate in duplicates {
            modelContext.delete(duplicate)
        }
        try modelContext.save()
        return .canonical(canonical)
    }
}

private extension UserPreferencesRecord {
    /// Total ordering used to pick the canonical row among duplicates that
    /// all share this build's current, decodable schema version —
    /// reconciliation only ever compares within that set (see
    /// `PersistenceStore.reconcileDuplicateUserPreferences(_:)` for why a
    /// schema-mismatched row is excluded before this comparison ever runs).
    /// The more recently updated row wins; a payload-content tiebreak
    /// (`base64EncodedString()`, not array position) makes the same
    /// duplicate set always resolve to the same winner regardless of what
    /// order `fetch()` happened to return them in. Which literal row wins a
    /// genuine tie is an arbitrary rule, same as any last-writer-wins policy
    /// is arbitrary at the moment of an actual tie; what matters is that it
    /// is the same arbitrary rule every time, not a different one per call.
    func isPreferred(over other: UserPreferencesRecord) -> Bool {
        if updatedAt != other.updatedAt { return updatedAt > other.updatedAt }
        return payload.base64EncodedString() > other.payload.base64EncodedString()
    }
}
