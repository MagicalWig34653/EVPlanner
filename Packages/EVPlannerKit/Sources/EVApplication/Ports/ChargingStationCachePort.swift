import EVCore
import EVDomain
import Foundation

/// A cache entry for one charging station fetched from an external
/// provider, carrying its own TTL bookkeeping. `EVChargingAPIClient`'s
/// GoingElectricCache is the policy layer that computes `expiresAt` and
/// decides staleness; this port is a pure storage contract.
public struct CachedChargingStation: Sendable, Codable, Hashable {
    public let station: ChargingStation
    public let fetchedAt: Date
    public let expiresAt: Date

    public init(station: ChargingStation, fetchedAt: Date, expiresAt: Date) {
        self.station = station
        self.fetchedAt = fetchedAt
        self.expiresAt = expiresAt
    }
}

/// Implemented by `EVPersistence` (`LocalStore` only — never `SyncedStore`,
/// per ADR-0019: raw GoingElectric data is never synced via CloudKit).
///
/// **Known scope limit (Codex review, accepted for this slice, not fixed):**
/// entry identity is `station.observations.first?.upstreamStationID` alone,
/// with no source discriminator. This is harmless while GoingElectric is
/// the only cache writer (Slice 4's explicit single-source scope), but a
/// second provider with an overlapping upstream ID would collide, and
/// `deleteAll()` would wipe every provider's rows, not just one provider's.
/// Whichever slice adds a second `ChargingStationPort` implementation must
/// widen identity to `(SourceID, upstreamStationID)` and scope `deleteAll()`
/// accordingly before that provider ships.
public protocol ChargingStationCachePort: Sendable {
    func store(_ entries: [CachedChargingStation]) async throws
    /// Returns only entries where `now < expiresAt`. An expired entry is
    /// NEVER returned, regardless of whether its row still physically
    /// exists in storage.
    func fetch(
        upstreamIDs: [String],
        asOf now: Date
    ) async throws -> [CachedChargingStation]
    func fetch(
        near coordinate: Coordinate,
        radius: Distance,
        asOf now: Date
    ) async throws -> [CachedChargingStation]
    /// Opportunistic physical deletion of rows already past their
    /// `expiresAt` — called at launch/access/background-refresh
    /// opportunities, per ADR-0019's "logical invalidation is immediate,
    /// physical deletion is best-effort" split.
    func deleteExpired(asOf now: Date) async throws
    /// Synchronous full wipe of every cached row — used for
    /// locally-initiated disablement and a classified, provider-confirmed
    /// credential revocation. NEVER call this for an ordinary per-request
    /// auth failure (see ChargingStationError's doc comment).
    func deleteAll() async throws
}
