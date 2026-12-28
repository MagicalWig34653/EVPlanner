import EVCore

public enum ExclusionScope: Sendable, Codable, Hashable {
    case global
    case country(ISOCountryCode)
}

public struct ExclusionRule: Sendable, Codable, Hashable {
    public let organization: OrganizationIdentity
    public let scope: ExclusionScope
    public let reason: String

    public init(organization: OrganizationIdentity, scope: ExclusionScope, reason: String) {
        self.organization = organization
        self.scope = scope
        self.reason = reason
    }
}
