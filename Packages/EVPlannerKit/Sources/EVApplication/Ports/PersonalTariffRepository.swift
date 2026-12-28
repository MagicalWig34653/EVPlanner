import EVCore
import EVDomain

/// CRUD for `PersonalTariff` (`SyncedStore`, `04-PERSISTENCE-AND-SYNC.md`).
/// Implemented by `EVPersistence`.
public protocol PersonalTariffRepository: Sendable {
    func save(_ tariff: PersonalTariff) async throws
    func fetch(id: PersonalTariffID) async throws -> PersonalTariff?
    func fetchAll() async throws -> [PersonalTariff]
    func delete(id: PersonalTariffID) async throws
}
