import Foundation

/// Response-instance identity, not stable route identity — two separate
/// route-planning calls for what a human would call "the same road" produce two
/// different IDs. Nothing in this codebase through the currently-planned slices
/// needs cross-call route identity.
public struct RouteCandidateID: Sendable, Codable, Hashable, RawRepresentable {
    public let rawValue: UUID

    public init(rawValue: UUID) {
        self.rawValue = rawValue
    }

    public init() {
        self.rawValue = UUID()
    }
}
