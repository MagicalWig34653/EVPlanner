import EVCore
import EVDomain
import SwiftData
import Testing
@testable import EVPersistence

@Suite("CountryChargingPolicy persistence roundtrip", .serialized)
struct CountryChargingPolicyRoundtripTests {
    @Test func saveFetchUpdateDeleteAndIdentityValidation() async throws {
        let container = try PersistenceContainerFactory.makeContainer(inMemory: true)
        let store = PersistenceStore(modelContainer: container)
        let original = policy(rankingWeight: 0.5)

        try await store.save(original)
        #expect(try await store.fetch(id: original.id) == original)

        let updated = policy(id: original.id, rankingWeight: 0.9)
        try await store.save(updated)
        #expect(try await store.fetchAll() == [updated])

        try await store.delete(id: original.id)
        #expect(try await store.fetch(id: original.id) == nil)

        let context = ModelContext(container)
        let corrupted = try CountryChargingPolicyRecord.makeRecord(from: policy())
        let corruptedID = CountryChargingPolicyID()
        corrupted.id = corruptedID.rawValue
        context.insert(corrupted)
        try context.save()
        do {
            _ = try await store.fetch(id: corruptedID)
            Issue.record("Expected payload identity mismatch to throw")
        } catch is PersistenceError {}
    }

    private func policy(id: CountryChargingPolicyID = CountryChargingPolicyID(), rankingWeight: Double) -> CountryChargingPolicy {
        let organization = OrganizationIdentity(id: "network", displayName: "Network", role: .roamingNetwork)
        return CountryChargingPolicy(
            id: id,
            country: ISOCountryCode(raw: "DE"),
            preferred: [ProviderPreference(organization: organization, role: .roamingNetwork, weight: 0.8)],
            allowed: [organization],
            excluded: [],
            roamingConstraint: RoamingConstraint(allowRoaming: true, preferredRoamingNetworks: [organization]),
            rankingWeight: rankingWeight,
            fallbackBehavior: .inheritGlobalDefault
        )
    }

    private func policy() -> CountryChargingPolicy {
        policy(rankingWeight: 0.5)
    }
}
