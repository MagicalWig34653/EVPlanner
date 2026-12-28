import EVCore
import EVDomain

/// CRUD for `VehicleProfile` (`SyncedStore`, `04-PERSISTENCE-AND-SYNC.md`).
/// Implemented by `EVPersistence`.
public protocol VehicleProfileRepository: Sendable {
    func save(_ profile: VehicleProfile) async throws
    func fetch(id: VehicleProfileID) async throws -> VehicleProfile?
    func fetchAll() async throws -> [VehicleProfile]
    func delete(id: VehicleProfileID) async throws
}
