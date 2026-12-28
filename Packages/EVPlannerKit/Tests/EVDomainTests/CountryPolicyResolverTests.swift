import EVCore
import Testing
@testable import EVDomain

@Suite("CountryPolicyResolver")
struct CountryPolicyResolverTests {
    @Test func stationsAcrossFixtureBorderUseAndNameDifferentPolicies() {
        let germany = policy("DE")
        let france = policy("FR")
        let fallback = policy("ZZ")

        let eastOfBorder = CountryPolicyResolver.resolve(country: .init(raw: "DE"), among: [germany, france], globalDefault: fallback)
        let westOfBorder = CountryPolicyResolver.resolve(country: .init(raw: "FR"), among: [germany, france], globalDefault: fallback)

        #expect(eastOfBorder.policy == germany)
        #expect(westOfBorder.policy == france)
        #expect(eastOfBorder.fact.appliedRule == "CountryChargingPolicy(DE)")
        #expect(westOfBorder.fact.appliedRule == "CountryChargingPolicy(FR)")
    }

    @Test func fallbackBehaviorChangesExplanationButAlwaysReturnsDefault() {
        let inherited = policy("ZZ", fallback: .inheritGlobalDefault)
        let permissive = policy("ZZ", fallback: .permissive)
        let inheritedResult = CountryPolicyResolver.resolve(country: nil, among: [], globalDefault: inherited)
        let permissiveResult = CountryPolicyResolver.resolve(country: .init(raw: "AT"), among: [], globalDefault: permissive)
        #expect(inheritedResult.policy == inherited)
        #expect(inheritedResult.fact.statement.contains("inherited the global default policy"))
        #expect(permissiveResult.policy == permissive)
        #expect(permissiveResult.fact.statement.contains("no country-specific restrictions apply"))
    }

    private func policy(_ country: String, fallback: FallbackBehavior = .inheritGlobalDefault) -> CountryChargingPolicy {
        CountryChargingPolicy(id: .init(), country: .init(raw: country), preferred: [], allowed: [], excluded: [], roamingConstraint: nil, rankingWeight: 1, fallbackBehavior: fallback)
    }
}
