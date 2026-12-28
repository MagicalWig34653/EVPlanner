public struct RoamingConstraint: Sendable, Codable, Hashable {
    public let allowRoaming: Bool
    public let preferredRoamingNetworks: [OrganizationIdentity]

    public init(allowRoaming: Bool, preferredRoamingNetworks: [OrganizationIdentity]) {
        self.allowRoaming = allowRoaming
        self.preferredRoamingNetworks = preferredRoamingNetworks
    }
}
