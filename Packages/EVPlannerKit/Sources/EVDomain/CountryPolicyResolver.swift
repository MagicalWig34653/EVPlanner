import EVCore

/// Selects the policy for one already-geocoded station. Reverse geocoding and
/// per-plan caching remain application/adapter responsibilities.
public enum CountryPolicyResolver {
    public static func resolve(
        country: ISOCountryCode?,
        among policies: [CountryChargingPolicy],
        globalDefault: CountryChargingPolicy
    ) -> (policy: CountryChargingPolicy, fact: PlanExplanation.Fact) {
        if let country, let policy = policies.first(where: { $0.country == country }) {
            return (policy, PlanExplanation.Fact(
                stage: .constraintFiltering,
                statement: "Applied the country-scoped charging policy for \(country.raw).",
                appliedRule: "CountryChargingPolicy(\(country.raw))"
            ))
        }

        let statement: String
        switch globalDefault.fallbackBehavior {
        case .inheritGlobalDefault:
            statement = "No matching country policy was found; inherited the global default policy."
        case .permissive:
            statement = "No matching country policy was found; no country-specific restrictions apply."
        }
        return (globalDefault, PlanExplanation.Fact(
            stage: .constraintFiltering,
            statement: statement,
            appliedRule: "CountryChargingPolicy.fallback(\(globalDefault.fallbackBehavior))"
        ))
    }
}
