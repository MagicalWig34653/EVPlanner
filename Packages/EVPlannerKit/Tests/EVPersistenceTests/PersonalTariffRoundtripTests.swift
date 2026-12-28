import EVCore
import EVDomain
import Foundation
import SwiftData
import Testing
@testable import EVPersistence

@Suite("PersonalTariff persistence roundtrip", .serialized)
struct PersonalTariffRoundtripTests {
    @Test func saveFetchUpdateDeleteAndIdentityValidation() async throws {
        let container = try PersistenceContainerFactory.makeContainer(inMemory: true)
        let store = PersistenceStore(modelContainer: container)
        let original = tariff(priority: 2)

        try await store.save(original)
        #expect(try await store.fetch(id: original.id) == original)

        let updated = tariff(id: original.id, priority: 1)
        try await store.save(updated)
        #expect(try await store.fetchAll() == [updated])

        try await store.delete(id: original.id)
        #expect(try await store.fetch(id: original.id) == nil)

        let context = ModelContext(container)
        let corrupted = try PersonalTariffRecord.makeRecord(from: tariff())
        let corruptedID = PersonalTariffID()
        corrupted.id = corruptedID.rawValue
        context.insert(corrupted)
        try context.save()
        do {
            _ = try await store.fetch(id: corruptedID)
            Issue.record("Expected payload identity mismatch to throw")
        } catch is PersistenceError {}
    }

    private func tariff(id: PersonalTariffID = PersonalTariffID(), priority: Int = 2) -> PersonalTariff {
        PersonalTariff(
            id: id,
            organization: OrganizationIdentity(id: "network", displayName: "Network", role: .roamingNetwork),
            countryScope: ISOCountryCode(raw: "DE"),
            components: TariffComponents(
                energyRate: Money(minorUnits: 39, currency: CurrencyCode(raw: "EUR")),
                sessionFee: nil,
                blockingFee: nil
            ),
            validity: DateInterval(start: Date(timeIntervalSince1970: 1_700_000_000), duration: 86_400),
            priority: priority
        )
    }
}
