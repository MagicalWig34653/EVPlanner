import EVCore

public struct ProviderPreference: Sendable, Codable, Hashable {
    public let organization: OrganizationIdentity
    public let role: OrganizationRole
    public let weight: Double

    public init(organization: OrganizationIdentity, role: OrganizationRole, weight: Double) {
        self.organization = organization
        self.role = role
        self.weight = weight
    }
}

public struct CountryChargingPolicy: Sendable, Codable, Identifiable, Hashable {
    public typealias ID = CountryChargingPolicyID

    public let id: CountryChargingPolicyID
    public let country: ISOCountryCode
    public let preferred: [ProviderPreference]
    public let allowed: [OrganizationIdentity]
    public let excluded: [ExclusionRule]
    public let roamingConstraint: RoamingConstraint?
    public let rankingWeight: Double
    public let fallbackBehavior: FallbackBehavior

    public init(
        id: CountryChargingPolicyID,
        country: ISOCountryCode,
        preferred: [ProviderPreference],
        allowed: [OrganizationIdentity],
        excluded: [ExclusionRule],
        roamingConstraint: RoamingConstraint?,
        rankingWeight: Double,
        fallbackBehavior: FallbackBehavior
    ) {
        self.id = id
        self.country = country
        self.preferred = preferred
        self.allowed = allowed
        self.excluded = excluded
        self.roamingConstraint = roamingConstraint
        self.rankingWeight = rankingWeight
        self.fallbackBehavior = fallbackBehavior
    }
}

public extension CountryChargingPolicy {
    /// The permissive fallback `CountryPolicyResolver` returns when no
    /// country-specific `CountryChargingPolicy` has been configured for a
    /// station's resolved country. `country` uses ISO 3166-1's reserved
    /// "ZZ" ("unspecified") code as a placeholder — `CountryPolicyResolver`
    /// never matches a station's real resolved country against this value,
    /// it only ever returns this policy as-is in its no-match branch.
    static let globalDefault = CountryChargingPolicy(
        id: CountryChargingPolicyID(),
        country: ISOCountryCode(raw: "ZZ"),
        preferred: [],
        allowed: [],
        excluded: [],
        roamingConstraint: nil,
        rankingWeight: 0,
        fallbackBehavior: .permissive
    )
}
