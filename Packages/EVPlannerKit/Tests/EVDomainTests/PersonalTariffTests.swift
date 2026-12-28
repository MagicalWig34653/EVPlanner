import EVCore
import Foundation
import Testing
@testable import EVDomain

@Suite("Tariff and country policy values")
struct PersonalTariffTests {
    @Test func tariffAndPolicyCodableRoundTripsPreserveIdentity() throws {
        let organization = OrganizationIdentity(
            id: "network",
            displayName: "Example Network",
            role: .roamingNetwork
        )
        let eur = CurrencyCode(raw: "EUR")
        let tariff = PersonalTariff(
            id: PersonalTariffID(rawValue: UUID(uuidString: "0364BA4F-522A-4CDB-BC78-D50CF6507A12")!),
            organization: organization,
            countryScope: ISOCountryCode(raw: "DE"),
            components: .init(
                energyRate: .init(minorUnits: 39, currency: eur),
                sessionFee: nil,
                blockingFee: nil
            ),
            validity: DateInterval(
                start: Date(timeIntervalSince1970: 1_700_000_000),
                duration: 86_400
            ),
            priority: 1
        )
        let policy = CountryChargingPolicy(
            id: CountryChargingPolicyID(rawValue: UUID(uuidString: "1E8ED7E0-A15A-484A-A006-D911860B70CC")!),
            country: ISOCountryCode(raw: "DE"),
            preferred: [.init(organization: organization, role: .roamingNetwork, weight: 0.8)],
            allowed: [organization],
            excluded: [],
            roamingConstraint: .init(allowRoaming: true, preferredRoamingNetworks: [organization]),
            rankingWeight: 0.7,
            fallbackBehavior: .inheritGlobalDefault
        )

        let decodedTariff = try JSONDecoder().decode(
            PersonalTariff.self,
            from: JSONEncoder().encode(tariff)
        )
        let decodedPolicy = try JSONDecoder().decode(
            CountryChargingPolicy.self,
            from: JSONEncoder().encode(policy)
        )

        #expect(decodedTariff == tariff)
        #expect(decodedTariff.id == tariff.id)
        #expect(decodedPolicy == policy)
        #expect(decodedPolicy.id == policy.id)
    }
}
