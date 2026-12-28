import EVCore
import EVDomain

/// CRUD for `TripCheckpoint`, the synced projection of `ActiveTrip` written at
/// every state transition (`SyncedStore`, `04-PERSISTENCE-AND-SYNC.md`).
/// Implemented by `EVPersistence`.
public protocol TripCheckpointRepository: Sendable {
    func save(_ checkpoint: TripCheckpoint) async throws
    func fetchLatest(forPlan planID: TripPlanID) async throws -> TripCheckpoint?
    func fetchAll(forPlan planID: TripPlanID) async throws -> [TripCheckpoint]
}
