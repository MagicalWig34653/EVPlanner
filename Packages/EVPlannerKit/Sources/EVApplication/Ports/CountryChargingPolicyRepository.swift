import EVCore
import EVDomain

/// CRUD for `CountryChargingPolicy` (`SyncedStore`, `04-PERSISTENCE-AND-SYNC.md`).
/// Implemented by `EVPersistence`.
public protocol CountryChargingPolicyRepository: Sendable {
    func save(_ policy: CountryChargingPolicy) async throws
    func fetch(id: CountryChargingPolicyID) async throws -> CountryChargingPolicy?
    func fetchAll() async throws -> [CountryChargingPolicy]
    func delete(id: CountryChargingPolicyID) async throws
}
