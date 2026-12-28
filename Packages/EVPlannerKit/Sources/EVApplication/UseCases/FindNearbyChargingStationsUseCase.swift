import EVCore
import EVDomain
import Foundation

public struct SourceAttribution: Sendable, Equatable, Hashable {
    public let sourceID: ChargingDataObservation.SourceID
    public let displayName: String
    public let detailURL: URL?
}

public struct DisclosedChargingStation: Sendable, Equatable, Identifiable {
    public let station: ChargingStation
    public let attributions: [SourceAttribution]
    public let disclosure: ChargingDataAgePolicy.Disclosure
    public let confidence: DataConfidence

    public var id: ChargingSiteID { station.id }

    /// Throws rather than silently producing a station with zero
    /// attributions - ADR-0019 requirement #5 makes attribution mandatory
    /// (CLAUDE.md: "Never silently invent a charger" extends to "never
    /// silently drop where a charger's data came from").
    public enum ConstructionError: Error, Sendable, Equatable {
        case noObservations
    }

    public init(station: ChargingStation, fetchedAt: Date, asOf now: Date) throws(ConstructionError) {
        guard !station.observations.isEmpty else { throw ConstructionError.noObservations }
        self.station = station
        self.attributions = station.observations.map {
            SourceAttribution(
                sourceID: $0.source,
                displayName: Self.displayName(for: $0.source),
                detailURL: $0.detailURL
            )
        }
        self.disclosure = ChargingDataAgePolicy.disclosure(forFetchedAt: fetchedAt, asOf: now)
        self.confidence = station.identity.confidence
    }

    private static func displayName(for sourceID: ChargingDataObservation.SourceID) -> String {
        sourceID.raw == "goingelectric" ? "GoingElectric" : sourceID.raw
    }
}

public struct FindNearbyChargingStationsUseCase: Sendable {
    private let stationPort: ChargingStationPort
    private let cache: ChargingStationCachePort
    private let clock: ClockProviding

    public init(stationPort: ChargingStationPort, cache: ChargingStationCachePort, clock: ClockProviding) {
        self.stationPort = stationPort
        self.cache = cache
        self.clock = clock
    }

    /// Reads the cache first (`ChargingStationCachePort.fetch` already
    /// excludes anything past its 24h expiry per its own contract - never
    /// re-derive that here), but **only for unfiltered requests**.
    /// `ChargingStationCachePort`'s cache key is coordinate+radius alone
    /// (Slice 4) - it cannot record which `connectors` filter produced a
    /// cached row. Reusing a cache entry populated by a different (or no)
    /// filter as if it satisfied this request's filter would silently
    /// under- or over-represent which stations are actually compatible
    /// (Codex review, Slice 6). A connector-filtered request therefore
    /// always queries live and is never stored under this coordinate+radius
    /// key, so it can never corrupt a later unfiltered read either.
    ///
    /// A cache HIT always wins over a live fetch, even if the caller could
    /// tolerate a live refresh - Slice 6 does not implement a "force
    /// refresh" action; that's a future enhancement, not silently invented
    /// here.
    ///
    /// After fetching, results are additionally filtered to stations whose
    /// own reported connectors actually include one of the requested types.
    /// This is required, not redundant with the provider's own filter:
    /// `GoingElectricClient` silently omits its `plugs` parameter (returning
    /// every station, unfiltered) when none of the requested connector
    /// types map to a supported provider code - without this filter, a
    /// CCS-only vehicle could otherwise be shown a CHAdeMO-only station as
    /// if it were a live search result for its own connectors.
    public func stations(
        nearby coordinate: Coordinate,
        radius: Distance,
        connectors: [ConnectorType]
    ) async throws -> [DisclosedChargingStation] {
        let requestedAt = clock.now

        if connectors.isEmpty {
            let cached = try await cache.fetch(near: coordinate, radius: radius, asOf: requestedAt)
            if !cached.isEmpty {
                return try cached.map {
                    try DisclosedChargingStation(station: $0.station, fetchedAt: $0.fetchedAt, asOf: requestedAt)
                }
            }
        }

        let fetched = try await stationPort.stations(
            nearby: coordinate,
            radius: radius,
            connectors: connectors
        )
        guard !fetched.isEmpty else { return [] }

        let fetchedAt = clock.now
        if connectors.isEmpty {
            let expiresAt = fetchedAt.addingTimeInterval(ChargingDataAgePolicy.cacheTTL.seconds)
            try await cache.store(fetched.map {
                CachedChargingStation(station: $0, fetchedAt: fetchedAt, expiresAt: expiresAt)
            })
        }

        let relevant = connectors.isEmpty
            ? fetched
            : fetched.filter { station in
                station.connectors.contains { connectors.contains($0.connectorType) }
            }

        return try relevant.map {
            try DisclosedChargingStation(station: $0, fetchedAt: fetchedAt, asOf: fetchedAt)
        }
    }
}
