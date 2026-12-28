public struct OrganizationIdentity: Sendable, Codable, Hashable, Identifiable {
    public let id: String
    public let displayName: String
    public let role: OrganizationRole

    public init(id: String, displayName: String, role: OrganizationRole) {
        self.id = id
        self.displayName = displayName
        self.role = role
    }
}
