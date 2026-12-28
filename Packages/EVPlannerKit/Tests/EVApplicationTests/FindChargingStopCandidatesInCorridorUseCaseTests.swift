import EVApplication
import EVCore
import EVDomain
import Foundation
import Testing

@Suite("Find charging-stop candidates in corridor")
struct FindChargingStopCandidatesInCorridorUseCaseTests {
    private let corridor = RouteCorridor(tiles: [
        BoundingBox(
            southWest: Coordinate(latitude: 48, longitude: 11),
            northEast: Coordinate(latitude: 49, longitude: 12)
        ),
    ])
    private let arrival = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func composesIdentityResolutionAndConstraintFiltering() async throws {
        let raw = [station(id: "shared", latitude: 48.1), station(id: "shared", latitude: 48.1)]
        let connectors: [ConnectorType] = [.type2]
        let minimumPower = Power.kilowatts(20)
        let exclusions: [ExclusionRule] = []
        let port = CorridorStationPortFake(result: .success(raw))
        let useCase = FindChargingStopCandidatesInCorridorUseCase(stationPort: port, reverseGeocoding: GeocodingFake())

        let result = try await useCase.stations(
            inCorridor: corridor,
            connectors: connectors,
            minimumPower: minimumPower,
            exclusions: exclusions,
            asOf: arrival
        )
        let expected = ConstraintFilter.filter(
            ChargingSiteIdentityResolver.resolve(raw),
            connectors: connectors,
            minimumPower: minimumPower,
            exclusions: exclusions,
            asOf: arrival
        )

        #expect(result.stations == expected)
        #expect(await port.corridorCalls.count == 1)
    }

    /// Codex review, Slice 7: the previous version of this test computed
    /// its expected value by calling resolver-then-filter, the same order
    /// production uses, which cannot distinguish "correct order" from
    /// "coincidentally the same either way." This test instead constructs
    /// two proximate, same-operator stations whose connectors only union
    /// into a compatible set after merging — filtering them independently
    /// BEFORE resolving would drop one and never merge the other, producing
    /// a genuinely different (and wrong) result. Asserting production
    /// matches the resolve-then-filter answer, and differs from the
    /// filter-then-resolve one, proves the actual call order, not just that
    /// composition happened.
    @Test func resolvesIdentityBeforeFilteringNotAfter() async throws {
        let type2Only = station(id: "type2-only", latitude: 48.1, connectorType: .type2)
        let ccsOnly = station(id: "ccs-only", latitude: 48.1, connectorType: .ccs)
        let raw = [type2Only, ccsOnly]
        let connectors: [ConnectorType] = [.ccs]
        let port = CorridorStationPortFake(result: .success(raw))
        let useCase = FindChargingStopCandidatesInCorridorUseCase(stationPort: port, reverseGeocoding: GeocodingFake())

        let result = try await useCase.stations(
            inCorridor: corridor,
            connectors: connectors,
            minimumPower: nil,
            exclusions: [],
            asOf: arrival
        )

        let resolveThenFilter = ConstraintFilter.filter(
            ChargingSiteIdentityResolver.resolve(raw),
            connectors: connectors,
            minimumPower: nil,
            exclusions: [],
            asOf: arrival
        )
        let filterThenResolve = ChargingSiteIdentityResolver.resolve(
            ConstraintFilter.filter(raw, connectors: connectors, minimumPower: nil, exclusions: [], asOf: arrival)
        )

        #expect(resolveThenFilter != filterThenResolve, "The two orderings must genuinely diverge for this fixture")
        #expect(result.stations == resolveThenFilter)
        #expect(result.stations.first?.observations.count == 2, "The merged station must carry both raw stations' observations")
    }

    @Test func chargingStationErrorPropagatesUnwrapped() async {
        let expected = ChargingStationError.transportFailure("offline")
        let useCase = FindChargingStopCandidatesInCorridorUseCase(
            stationPort: CorridorStationPortFake(result: .failure(expected)),
            reverseGeocoding: GeocodingFake()
        )

        await #expect(throws: expected) {
            try await useCase.stations(
                inCorridor: corridor,
                connectors: [],
                minimumPower: nil,
                exclusions: [],
                asOf: arrival
            )
        }
    }

    @Test func emptyRawResultReturnsEmpty() async throws {
        let useCase = FindChargingStopCandidatesInCorridorUseCase(
            stationPort: CorridorStationPortFake(result: .success([])),
            reverseGeocoding: GeocodingFake()
        )

        let result = try await useCase.stations(
            inCorridor: corridor,
            connectors: [],
            minimumPower: nil,
            exclusions: [],
            asOf: arrival
        )

        #expect(result.stations.isEmpty)
    }

    @Test func countryScopedExclusionFromResolvedPolicyDropsStationNotCoveredByGlobalList() async throws {
        let excludedOperator = OrganizationIdentity(id: "excluded-de", displayName: "Excluded", role: .chargePointOperator)
        let excludedStation = station(id: "de-excluded", latitude: 48.1, operatorIdentity: excludedOperator)
        let keptStation = station(id: "de-kept", latitude: 48.5)
        let raw = [excludedStation, keptStation]
        let germanPolicy = CountryChargingPolicy(
            id: CountryChargingPolicyID(),
            country: ISOCountryCode(raw: "DE"),
            preferred: [],
            allowed: [],
            excluded: [ExclusionRule(organization: excludedOperator, scope: .country(ISOCountryCode(raw: "DE")), reason: "test")],
            roamingConstraint: nil,
            rankingWeight: 0,
            fallbackBehavior: .permissive
        )
        let geocoding = GeocodingFake(country: ISOCountryCode(raw: "DE"))
        let useCase = FindChargingStopCandidatesInCorridorUseCase(
            stationPort: CorridorStationPortFake(result: .success(raw)),
            reverseGeocoding: geocoding
        )

        let result = try await useCase.stations(
            inCorridor: corridor,
            connectors: [],
            minimumPower: nil,
            exclusions: [],
            countryPolicies: [germanPolicy],
            globalDefaultPolicy: .globalDefault,
            asOf: arrival
        )

        #expect(!result.stations.contains { $0.id == excludedStation.id })
        #expect(result.stations.contains { $0.id == keptStation.id })
        #expect(result.countries[keptStation.id] == ISOCountryCode(raw: "DE"))
        #expect(result.countryPolicies[keptStation.id]?.id == germanPolicy.id)
    }

    @Test func stationCountryFromTheProviderNeedsNoGeocoding() async throws {
        // Geocoding every station of a long corridor gets throttled by the
        // system and used to fail the whole plan.
        let port = CorridorStationPortFake(result: .success([station(id: "a", latitude: 48.1, country: ISOCountryCode(raw: "DE"))]))
        let useCase = FindChargingStopCandidatesInCorridorUseCase(stationPort: port, reverseGeocoding: ThrottledGeocodingFake())

        let result = try await useCase.stations(inCorridor: corridor, connectors: [.type2], minimumPower: nil, exclusions: [], asOf: arrival)

        let kept = try #require(result.stations.first)
        #expect(result.countries[kept.id] == ISOCountryCode(raw: "DE"))
    }

    private func station(
        id: String,
        latitude: Double,
        connectorType: ConnectorType = .type2,
        country: ISOCountryCode? = nil,
        operatorIdentity: OrganizationIdentity = OrganizationIdentity(id: "operator", displayName: "Operator", role: .chargePointOperator)
    ) -> ChargingStation {
        let source = ChargingDataObservation.SourceID(raw: "goingelectric")
        return ChargingStation(
            id: ChargingSiteID(),
            coordinate: Coordinate(latitude: latitude, longitude: 11.5),
            operatorIdentity: operatorIdentity,
            connectors: [ConnectorCapability(connectorType: connectorType, maxPower: .kilowatts(22))],
            accessRestriction: .publicAccess,
            observations: [ChargingDataObservation(source: source, upstreamStationID: id, fetchedAt: arrival, freshness: .fresh, detailURL: nil)],
            identity: ChargingSiteIdentity(confidence: .singleSource, mergedFrom: [source]),
            country: country
        )
    }
}

private actor CorridorStationPortFake: ChargingStationPort {
    struct CorridorCall: Sendable, Equatable {
        let corridor: RouteCorridor
        let connectors: [ConnectorType]
    }

    let result: Result<[ChargingStation], Error>
    private(set) var corridorCalls: [CorridorCall] = []

    init(result: Result<[ChargingStation], Error>) {
        self.result = result
    }

    func stations(inCorridor corridor: RouteCorridor, connectors: [ConnectorType]) async throws -> [ChargingStation] {
        corridorCalls.append(CorridorCall(corridor: corridor, connectors: connectors))
        return try result.get()
    }

    func stations(nearby coordinate: Coordinate, radius: Distance, connectors: [ConnectorType]) async throws -> [ChargingStation] {
        []
    }

    func station(id upstreamID: String) async throws -> ChargingStation? { nil }
}

private struct GeocodingFake: ReverseGeocodingPort {
    let country: ISOCountryCode?
    init(country: ISOCountryCode? = nil) {
        self.country = country
    }
    func countryCode(at coordinate: Coordinate) async throws -> ISOCountryCode? { country }
}

private struct ThrottledGeocodingFake: ReverseGeocodingPort {
    func countryCode(at coordinate: Coordinate) async throws -> ISOCountryCode? { throw ReverseGeocodingError.rateLimited }
}
