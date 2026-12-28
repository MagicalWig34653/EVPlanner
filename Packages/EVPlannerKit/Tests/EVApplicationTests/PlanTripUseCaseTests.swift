import EVApplication
import EVCore
import EVDomain
import Foundation
import Testing

@Suite("PlanTripUseCase")
struct PlanTripUseCaseTests {
    @Test func happyPathReturnsFourProfilesInFixedOrderWithEnergizedPrimaryRoute() async throws {
        let fixture = Fixture()
        let primaryRoute = fixture.route
        let alternativeRoute = fixture.alternativeRoute
        let useCase = fixture.useCase(routes: [primaryRoute, alternativeRoute])

        let outcome = try await useCase.plan(
            request: fixture.request,
            startSoC: StateOfCharge(percentage: 80),
            constraint: fixture.constraint
        )
        let results = outcome.results

        #expect(outcome.routes.map(\.candidate.id) == [primaryRoute.id, alternativeRoute.id])
        #expect(outcome.routes.allSatisfy { $0.candidate.segments.allSatisfy { $0.energyEstimate != nil } })
        #expect(outcome.selectedRouteID == primaryRoute.id)
        #expect(results.count == 4)
        #expect(results.map(\.profile.id) == ["fastest", "cheapest", "balanced", "fewestStops"])
        #expect(results.allSatisfy { $0.route.id == primaryRoute.id })
        #expect(results.allSatisfy { $0.route.segments.allSatisfy { $0.energyEstimate != nil } })
        #expect(results.allSatisfy { $0.explanation.facts.count >= $0.optimizerResult.facts.count })
        #expect(results.allSatisfy { result in result.optimizerResult.facts.allSatisfy(result.explanation.facts.contains) })
    }

    @Test func planningAnAlternativeReusesTheFetchedRoutes() async throws {
        let fixture = Fixture()
        let alternativeRoute = fixture.alternativeRoute
        let directions = CountingDirectionsPort(routes: [fixture.route, alternativeRoute])
        let useCase = fixture.useCase(directions: directions)
        let first = try await useCase.plan(request: fixture.request, startSoC: StateOfCharge(percentage: 80), constraint: fixture.constraint)

        let second = try await useCase.plan(
            routeID: alternativeRoute.id, of: first,
            request: fixture.request, startSoC: StateOfCharge(percentage: 80), constraint: fixture.constraint
        )

        #expect(second.selectedRouteID == alternativeRoute.id)
        #expect(second.results.allSatisfy { $0.route.id == alternativeRoute.id })
        #expect(second.routes == first.routes)
        #expect(await directions.callCount == 1)
    }

    @Test func routeEnvelopeReportsWhetherAStopIsRequired() async throws {
        let fixture = Fixture()
        let useCase = fixture.useCase(routes: [fixture.route, fixture.longRoute])

        let outcome = try await useCase.plan(request: fixture.request, startSoC: StateOfCharge(percentage: 80), constraint: fixture.constraint)

        #expect(outcome.routes.map(\.envelope.outcome) == [.allSegmentsReachable, .stopRequired])
    }

    @Test func missingVehicleMapsToPlanTripError() async {
        let fixture = Fixture()
        let useCase = PlanTripUseCase(
            directions: FakeDirectionsPort(result: .success([fixture.route])),
            vehicleProfiles: FakeVehicleProfileRepository(),
            corridorCandidates: FindChargingStopCandidatesInCorridorUseCase(
                stationPort: PlanTripStationPort(result: .success([])),
                reverseGeocoding: PlanTripGeocodingFake()
            ),
            personalTariffs: PlanTripTariffRepositoryFake(),
            countryChargingPolicies: PlanTripCountryPolicyRepositoryFake()
        )

        await #expect(throws: PlanTripUseCase.PlanTripError.vehicleProfileNotFound) {
            try await useCase.plan(request: fixture.request, startSoC: StateOfCharge(percentage: 80), constraint: fixture.constraint)
        }
    }

    @Test func emptyDirectionsResultMapsToNoRouteFound() async {
        let fixture = Fixture()
        let useCase = fixture.useCase(routes: [])

        await #expect(throws: PlanTripUseCase.PlanTripError.noRouteFound) {
            try await useCase.plan(request: fixture.request, startSoC: StateOfCharge(percentage: 80), constraint: fixture.constraint)
        }
    }

    @Test func directionsAndChargingStationErrorsPropagateUnwrapped() async {
        let fixture = Fixture()
        let directionsError = DirectionsError.transportFailure("offline")
        let directionsUseCase = PlanTripUseCase(
            directions: FakeDirectionsPort(result: .failure(directionsError)),
            vehicleProfiles: FakeVehicleProfileRepository(profiles: [fixture.vehicle]),
            corridorCandidates: FindChargingStopCandidatesInCorridorUseCase(
                stationPort: PlanTripStationPort(result: .success([])),
                reverseGeocoding: PlanTripGeocodingFake()
            ),
            personalTariffs: PlanTripTariffRepositoryFake(),
            countryChargingPolicies: PlanTripCountryPolicyRepositoryFake()
        )
        await #expect(throws: directionsError) {
            try await directionsUseCase.plan(request: fixture.request, startSoC: StateOfCharge(percentage: 80), constraint: fixture.constraint)
        }

        let chargingError = ChargingStationError.transportFailure("offline")
        let chargingUseCase = fixture.useCase(routes: [fixture.route], stationResult: .failure(chargingError))
        await #expect(throws: chargingError) {
            try await chargingUseCase.plan(request: fixture.request, startSoC: StateOfCharge(percentage: 80), constraint: fixture.constraint)
        }
    }
}

private struct Fixture {
    let vehicleID = VehicleProfileID()
    var vehicle: VehicleProfile { ReferenceVehicleCatalog.defaultProfile(id: vehicleID) }
    var request: RouteRequest {
        RouteRequest(
            origin: Waypoint(coordinate: Coordinate(latitude: 52, longitude: 13)),
            destination: Waypoint(coordinate: Coordinate(latitude: 53, longitude: 12)),
            departureDate: Date(timeIntervalSince1970: 1_800_000_000),
            vehicleProfileID: vehicleID
        )
    }
    var constraint: PlannerConstraint { PlannerConstraint(reserve: StateOfCharge(percentage: 10)) }
    var route: RouteCandidate { makeRoute(latitude: 53) }
    var alternativeRoute: RouteCandidate { makeRoute(latitude: 54) }
    var longRoute: RouteCandidate { makeRoute(latitude: 55, distance: .kilometers(1_000)) }

    func useCase(directions: DirectionsPort) -> PlanTripUseCase {
        PlanTripUseCase(
            directions: directions,
            vehicleProfiles: FakeVehicleProfileRepository(profiles: [vehicle]),
            corridorCandidates: FindChargingStopCandidatesInCorridorUseCase(
                stationPort: PlanTripStationPort(result: .success([])),
                reverseGeocoding: PlanTripGeocodingFake()
            ),
            personalTariffs: PlanTripTariffRepositoryFake(),
            countryChargingPolicies: PlanTripCountryPolicyRepositoryFake()
        )
    }

    func useCase(
        routes: [RouteCandidate],
        stationResult: Result<[ChargingStation], Error> = .success([])
    ) -> PlanTripUseCase {
        PlanTripUseCase(
            directions: FakeDirectionsPort(result: .success(routes)),
            vehicleProfiles: FakeVehicleProfileRepository(profiles: [vehicle]),
            corridorCandidates: FindChargingStopCandidatesInCorridorUseCase(
                stationPort: PlanTripStationPort(result: stationResult),
                reverseGeocoding: PlanTripGeocodingFake()
            ),
            personalTariffs: PlanTripTariffRepositoryFake(),
            countryChargingPolicies: PlanTripCountryPolicyRepositoryFake()
        )
    }

    private func makeRoute(latitude: Double, distance: Distance = .kilometers(100)) -> RouteCandidate {
        let polyline = Polyline(coordinates: [
            Coordinate(latitude: 52, longitude: 13),
            Coordinate(latitude: latitude, longitude: 12),
        ])
        return RouteCandidate(
            polyline: polyline,
            segments: [RouteSegment(polyline: polyline, distance: distance, expectedSpeed: .kilometersPerHour(100))],
            expectedTravelTime: .seconds(3_600),
            trafficAware: true
        )
    }
}

private actor CountingDirectionsPort: DirectionsPort {
    private let routes: [RouteCandidate]
    private(set) var callCount = 0
    init(routes: [RouteCandidate]) { self.routes = routes }
    func route(for request: RouteRequest) async throws -> [RouteCandidate] {
        callCount += 1
        return routes
    }
}

private struct PlanTripStationPort: ChargingStationPort {
    let result: Result<[ChargingStation], Error>
    func stations(inCorridor corridor: RouteCorridor, connectors: [ConnectorType]) async throws -> [ChargingStation] { try result.get() }
    func stations(nearby coordinate: Coordinate, radius: Distance, connectors: [ConnectorType]) async throws -> [ChargingStation] { [] }
    func station(id upstreamID: String) async throws -> ChargingStation? { nil }
}

private struct PlanTripGeocodingFake: ReverseGeocodingPort {
    func countryCode(at coordinate: Coordinate) async throws -> ISOCountryCode? { nil }
}

private struct PlanTripTariffRepositoryFake: PersonalTariffRepository {
    func save(_ tariff: PersonalTariff) async throws {}
    func fetch(id: PersonalTariffID) async throws -> PersonalTariff? { nil }
    func fetchAll() async throws -> [PersonalTariff] { [] }
    func delete(id: PersonalTariffID) async throws {}
}

private struct PlanTripCountryPolicyRepositoryFake: CountryChargingPolicyRepository {
    func save(_ policy: CountryChargingPolicy) async throws {}
    func fetch(id: CountryChargingPolicyID) async throws -> CountryChargingPolicy? { nil }
    func fetchAll() async throws -> [CountryChargingPolicy] { [] }
    func delete(id: CountryChargingPolicyID) async throws {}
}
