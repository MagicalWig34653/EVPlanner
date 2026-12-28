import Foundation

public enum Freshness: Sendable, Codable, Hashable {
    case fresh
    case stale

    /// Returns `.fresh` while `now` is before `expiresAt`, and `.stale`
    /// otherwise, including when both dates are equal.
    public static func at(_ now: Date, expiresAt: Date) -> Freshness {
        now < expiresAt ? .fresh : .stale
    }
}
