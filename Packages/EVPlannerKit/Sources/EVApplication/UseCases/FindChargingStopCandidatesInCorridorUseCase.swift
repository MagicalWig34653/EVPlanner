import EVCore
import EVDomain
import Foundation

public struct FindChargingStopCandidatesInCorridorUseCase: Sendable {
    private let stationPort: ChargingStationPort
    private let reverseGeocoding: ReverseGeocodingPort

    public init(stationPort: ChargingStationPort, reverseGeocoding: ReverseGeocodingPort) {
        self.stationPort = stationPort
        self.reverseGeocoding = reverseGeocoding
    }

    /// The filtered candidates plus everything a caller needs to score them
    /// against country-scoped provider preference (`StopOptimizer`,
    /// ADR-0013): the resolved policy per station and the real reverse-
    /// geocoded country per station (which can differ from the policy's own
    /// `country` field when a station falls back to `globalDefaultPolicy`).
    public struct Candidates: Sendable {
        public let stations: [ChargingStation]
        public let countryPolicies: [ChargingSiteID: CountryChargingPolicy]
        public let countries: [ChargingSiteID: ISOCountryCode]
        public let countryPolicyFacts: [ChargingSiteID: PlanExplanation.Fact]
    }

    /// Corridor queries bypass `ChargingStationCachePort`: like the connector-
    /// filtered precedent in `FindNearbyChargingStationsUseCase`, the cache's
    /// coordinate+radius key cannot represent the query that produced a row.
    ///
    /// Only stations without a provider-stated country are geocoded: the
    /// system throttles geocoding long before a corridor is done.
    /// Reverse geocoding runs at most once per unique rounded coordinate for
    /// this call (ADR-0013's "cached per plan run" requirement) — stations at
    /// the same site never trigger a second lookup.
    public func stations(
        inCorridor corridor: RouteCorridor,
        connectors: [ConnectorType],
        minimumPower: Power?,
        exclusions: [ExclusionRule],
        countryPolicies policies: [CountryChargingPolicy] = [],
        globalDefaultPolicy: CountryChargingPolicy = .globalDefault,
        asOf arrivalTime: Date
    ) async throws -> Candidates {
        let raw = try await stationPort.stations(inCorridor: corridor, connectors: connectors)
        let resolved = ChargingSiteIdentityResolver.resolve(raw)

        var countryByCoordinate: [RoundedCoordinateKey: ISOCountryCode?] = [:]
        var countries: [ChargingSiteID: ISOCountryCode] = [:]
        var countryPoliciesByStation: [ChargingSiteID: CountryChargingPolicy] = [:]
        var facts: [ChargingSiteID: PlanExplanation.Fact] = [:]

        for station in resolved {
            let key = RoundedCoordinateKey(station.coordinate)
            let country: ISOCountryCode?
            if let stated = station.country {
                country = stated
            } else if let cached = countryByCoordinate[key] {
                country = cached
            } else {
                country = try await reverseGeocoding.countryCode(at: station.coordinate)
                countryByCoordinate[key] = country
            }
            if let country {
                countries[station.id] = country
            }
            let resolution = CountryPolicyResolver.resolve(country: country, among: policies, globalDefault: globalDefaultPolicy)
            countryPoliciesByStation[station.id] = resolution.policy
            facts[station.id] = resolution.fact
        }

        let filtered = ConstraintFilter.filter(
            resolved,
            connectors: connectors,
            minimumPower: minimumPower,
            exclusions: exclusions,
            countries: countries,
            countryPolicy: countryPoliciesByStation,
            asOf: arrivalTime
        )

        return Candidates(
            stations: filtered,
            countryPolicies: countryPoliciesByStation,
            countries: countries,
            countryPolicyFacts: facts
        )
    }
}

/// Collapses stations at effectively the same site (~1.1m precision at the
/// equator) into one reverse-geocoding call. Tightened from an initial ~11m
/// precision (Codex review, Slice 9): a coarser key could conflate two
/// distinct stations that are actually on opposite sides of a national
/// border, applying one station's resolved country — and therefore its
/// country-scoped exclusions and provider preference — to the other, which
/// would violate ADR-0013's per-station guarantee. At ~1.1m this residual
/// risk requires a border to run within about a meter of a charging site,
/// accepted as vanishingly unlikely rather than eliminated outright (doing
/// so would mean resolving every station individually with no caching at
/// all, defeating ADR-0013's own "cached per plan run" requirement).
private struct RoundedCoordinateKey: Hashable {
    private let latitude: Int
    private let longitude: Int

    init(_ coordinate: Coordinate) {
        latitude = Int((coordinate.latitude * 100_000).rounded())
        longitude = Int((coordinate.longitude * 100_000).rounded())
    }
}
