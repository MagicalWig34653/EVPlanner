import EVCore
import Foundation

public enum ChargingDataAgePolicy {
    /// ADR-0019's cache ceiling: 24 hours, fixed, never derived from any
    /// upstream cache-control hint. The single source of truth for this
    /// duration - GoingElectricCache.ttl (EVChargingAPIClient) is refactored
    /// (see below) to reference it instead of declaring its own literal.
    public static let cacheTTL: Duration = .seconds(24 * 60 * 60)

    /// ADR-0019 requirement #4: a displayed station whose fetchedAt is more
    /// than one hour old must show its fetch time, not just imply staleness.
    public static let disclosureThreshold: Duration = .seconds(60 * 60)

    public enum Disclosure: Sendable, Equatable {
        case recent
        case discloseFetchTime(Date)
    }

    /// "More than one hour" is strictly greater-than: exactly one hour old
    /// is still `.recent`. This is the OPPOSITE boundary convention from the
    /// cache TTL itself (`ChargingStationCachePort.fetch`'s `now < expiresAt`,
    /// where equality is expired) - document that asymmetry explicitly in a
    /// comment here so a future reader doesn't "fix" one to match the other.
    public static func disclosure(forFetchedAt fetchedAt: Date, asOf now: Date) -> Disclosure {
        now.timeIntervalSince(fetchedAt) > disclosureThreshold.seconds
            ? .discloseFetchTime(fetchedAt)
            : .recent
    }
}
