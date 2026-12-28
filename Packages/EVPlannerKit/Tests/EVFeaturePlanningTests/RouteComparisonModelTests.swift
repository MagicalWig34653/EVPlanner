import EVApplication
import EVCore
import EVDomain
import Foundation
import Testing
@testable import EVFeaturePlanning

@Suite("RouteComparisonModel")
@MainActor
struct RouteComparisonModelTests {
    @Test func planTransitionsIdlePlanningLoadedAndSelectsFirstProfile() async {
        let fixture = ComparisonFixture()
        let directions = ComparisonDirections(result: .success([fixture.route]))
        let model = fixture.model(directions: directions)

        #expect(model.state == .idle)
        model.plan(request: fixture.request, startSoC: StateOfCharge(percentage: 80), constraint: fixture.constraint)
        #expect(model.state == .planning)
        await comparisonWaitUntil { if case .loaded = model.state { true } else { false } }

        guard case let .loaded(outcome) = model.state else {
            Issue.record("Expected loaded state")
            return
        }
        #expect(outcome.results.count == 4)
        #expect(model.selectedProfileID == OptimizationProfile.fastest.id)
    }

    @Test func planTripErrorsMapToDistinctNonemptyPlanningFailures() async {
        let fixture = ComparisonFixture()
        let missingVehicle = fixture.model(
            directions: ComparisonDirections(result: .success([fixture.route])),
            includeVehicle: false
        )
        missingVehicle.plan(request: fixture.request, startSoC: StateOfCharge(percentage: 80), constraint: fixture.constraint)
        await comparisonWaitUntil { if case .failed = missingVehicle.state { true } else { false } }

        let noRoute = fixture.model(directions: ComparisonDirections(result: .success([])))
        noRoute.plan(request: fixture.request, startSoC: StateOfCharge(percentage: 80), constraint: fixture.constraint)
        await comparisonWaitUntil { if case .failed = noRoute.state { true } else { false } }

        guard case let .failed(missingFailure) = missingVehicle.state,
              case let .failed(noRouteFailure) = noRoute.state else {
            Issue.record("Expected failed states")
            return
        }
        #expect(missingFailure == .planTripVehicleProfileNotFound)
        #expect(noRouteFailure == .planTripNoRouteFound)
        #expect(!missingFailure.message.isEmpty)
        #expect(!noRouteFailure.message.isEmpty)
        #expect(missingFailure.message != noRouteFailure.message)
    }

    @Test func selectingProfileDoesNotRetriggerPlanning() async {
        let fixture = ComparisonFixture()
        let directions = ComparisonDirections(result: .success([fixture.route]))
        let model = fixture.model(directions: directions)
        model.plan(request: fixture.request, startSoC: StateOfCharge(percentage: 80), constraint: fixture.constraint)
        await comparisonWaitUntil { if case .loaded = model.state { true } else { false } }
        let callsBeforeSelection = await directions.callCount

        model.selectProfile(id: OptimizationProfile.cheapest.id)

        #expect(model.selectedProfileID == OptimizationProfile.cheapest.id)
        #expect(await directions.callCount == callsBeforeSelection)
    }

    @Test func choosingAnAlternativeChangesLinesAndPlanTogether() async {
        let fixture = ComparisonFixture()
        let first = fixture.route
        let second = fixture.secondRoute
        let directions = ComparisonDirections(result: .success([first, second]))
        let model = await loadedModel(fixture, directions: directions)

        model.selectRoute(id: second.id)

        // Until the plan is ready, the old line stays selected.
        #expect(model.pendingRouteID == second.id)
        #expect(selectedIDs(model) == [first.id, first.id])
        await comparisonWaitUntil { model.pendingRouteID == nil }
        #expect(selectedIDs(model) == [second.id, second.id])
        #expect(model.routeSelectionFailure == nil)
        #expect(await directions.callCount == 1)
    }

    @Test func alternativeThatCannotBePlannedIsNotSelected() async {
        let fixture = ComparisonFixture()
        let first = fixture.route
        let second = fixture.secondRoute
        let stations = ComparisonStations()
        let model = await loadedModel(fixture, directions: ComparisonDirections(result: .success([first, second])), stations: stations)
        await stations.fail()

        model.selectRoute(id: second.id)
        await comparisonWaitUntil { model.pendingRouteID == nil }

        #expect(selectedIDs(model) == [first.id, first.id])
        #expect(model.routeSelectionFailure == .chargingStationsUnavailable)
    }

    @Test func alternativeWithoutAFeasibleChargingPlanIsNotSelected() async {
        let fixture = ComparisonFixture()
        let first = fixture.route
        let unreachable = fixture.unreachableRoute
        let model = await loadedModel(fixture, directions: ComparisonDirections(result: .success([first, unreachable])))

        model.selectRoute(id: unreachable.id)
        await comparisonWaitUntil { model.pendingRouteID == nil }

        #expect(selectedIDs(model) == [first.id, first.id])
        #expect(model.routeSelectionFailure == .alternativeHasNoChargingPlan)
    }

    @Test func choosingTheSelectedRouteAgainDropsAPendingAlternative() async {
        let fixture = ComparisonFixture()
        let first = fixture.route
        let second = fixture.secondRoute
        let model = await loadedModel(fixture, directions: ComparisonDirections(result: .success([first, second])))

        model.selectRoute(id: second.id)
        model.selectRoute(id: first.id)
        for _ in 0..<200 { await Task.yield() }

        #expect(model.pendingRouteID == nil)
        #expect(selectedIDs(model) == [first.id, first.id])
    }

    @Test func mapsEveryDirectionsErrorToItsPlanningFailure() async {
        let cases: [(DirectionsError, PlanningFailure)] = [
            (.noRouteFound, .directionsNoRouteFound),
            (.locationNotRoutable, .directionsLocationNotRoutable),
            (.rateLimited, .directionsRateLimited),
            (.transportFailure("offline"), .directionsTransportFailure("offline")),
            (.providerFailure("provider"), .directionsProviderFailure("provider")),
            (.invalidRequest("bad"), .directionsInvalidRequest("bad")),
            (.invalidResponse("payload"), .directionsInvalidResponse("payload")),
        ]
        let fixture = ComparisonFixture()

        for (error, expected) in cases {
            let model = fixture.model(directions: ComparisonDirections(result: .failure(error)))
            model.plan(request: fixture.request, startSoC: StateOfCharge(percentage: 80), constraint: fixture.constraint)
            await comparisonWaitUntil { model.state == .failed(expected) }
            #expect(model.state == .failed(expected))
        }
    }

    private func loadedModel(
        _ fixture: ComparisonFixture,
        directions: ComparisonDirections,
        stations: ComparisonStations = ComparisonStations()
    ) async -> RouteComparisonModel {
        let model = fixture.model(directions: directions, stations: stations)
        model.plan(request: fixture.request, startSoC: StateOfCharge(percentage: 80), constraint: fixture.constraint)
        await comparisonWaitUntil { if case .loaded = model.state { true } else { false } }
        return model
    }

    /// The selected line on the map and the route the result was computed for.
    private func selectedIDs(_ model: RouteComparisonModel) -> [RouteCandidateID?] {
        guard case let .loaded(outcome) = model.state else { return [] }
        return [outcome.selectedRouteID, outcome.results.first?.route.id]
    }

    @Test func secondPlanSupersedesUncancellableFirstPlan() async {
        let fixture = ComparisonFixture()
        let directions = ComparisonDirections(uncancellableFirst: true)
        let model = fixture.model(directions: directions)
        let staleRoute = fixture.route
        let currentRoute = fixture.secondRoute

        model.plan(request: fixture.request, startSoC: StateOfCharge(percentage: 80), constraint: fixture.constraint)
        await comparisonWaitUntil { await directions.callCount == 1 }
        await directions.setResult(.success([currentRoute]))
        model.plan(request: fixture.request, startSoC: StateOfCharge(percentage: 80), constraint: fixture.constraint)
        await comparisonWaitUntil { if case .loaded = model.state { true } else { false } }

        guard case let .loaded(current) = model.state else {
            Issue.record("Expected current loaded state")
            return
        }
        #expect(current.results.first?.route.id == currentRoute.id)

        await directions.resumeFirst(with: [staleRoute])
        for _ in 0..<50 { await Task.yield() }
        guard case let .loaded(final) = model.state else {
            Issue.record("Expected loaded state to remain")
            return
        }
        #expect(final.results.first?.route.id == currentRoute.id)
    }
}

private struct ComparisonFixture {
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
    var secondRoute: RouteCandidate { makeRoute(latitude: 54) }
    var unreachableRoute: RouteCandidate { makeRoute(latitude: 55, distance: .kilometers(1_000)) }

    @MainActor
    func model(directions: ComparisonDirections, includeVehicle: Bool = true, stations: ComparisonStations = ComparisonStations()) -> RouteComparisonModel {
        let repository = ComparisonVehicleRepository(profiles: includeVehicle ? [vehicle] : [])
        return RouteComparisonModel(planTrip: PlanTripUseCase(
            directions: directions,
            vehicleProfiles: repository,
            corridorCandidates: FindChargingStopCandidatesInCorridorUseCase(
                stationPort: stations,
                reverseGeocoding: ComparisonGeocoding()
            ),
            personalTariffs: ComparisonTariffs(),
            countryChargingPolicies: ComparisonCountryPolicies()
        ))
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

private actor ComparisonDirections: DirectionsPort {
    private var result: Result<[RouteCandidate], DirectionsError>
    private var firstContinuation: CheckedContinuation<[RouteCandidate], Never>?
    private let uncancellableFirst: Bool
    private(set) var callCount = 0

    init(result: Result<[RouteCandidate], DirectionsError> = .success([]), uncancellableFirst: Bool = false) {
        self.result = result
        self.uncancellableFirst = uncancellableFirst
    }

    func route(for request: RouteRequest) async throws -> [RouteCandidate] {
        callCount += 1
        if uncancellableFirst, callCount == 1 {
            return await withCheckedContinuation { firstContinuation = $0 }
        }
        return try result.get()
    }

    func setResult(_ result: Result<[RouteCandidate], DirectionsError>) { self.result = result }
    func resumeFirst(with routes: [RouteCandidate]) {
        firstContinuation?.resume(returning: routes)
        firstContinuation = nil
    }
}

private actor ComparisonVehicleRepository: VehicleProfileRepository {
    private let profiles: [VehicleProfile]
    init(profiles: [VehicleProfile]) { self.profiles = profiles }
    func save(_ profile: VehicleProfile) async throws {}
    func fetch(id: VehicleProfileID) async throws -> VehicleProfile? { profiles.first { $0.id == id } }
    func fetchAll() async throws -> [VehicleProfile] { profiles }
    func delete(id: VehicleProfileID) async throws {}
}

private actor ComparisonStations: ChargingStationPort {
    private var fails = false
    func fail() { fails = true }
    func stations(inCorridor corridor: RouteCorridor, connectors: [ConnectorType]) async throws -> [ChargingStation] {
        if fails { throw ChargingStationError.transportFailure("offline") }
        return []
    }
    func stations(nearby coordinate: Coordinate, radius: Distance, connectors: [ConnectorType]) async throws -> [ChargingStation] { [] }
    func station(id upstreamID: String) async throws -> ChargingStation? { nil }
}

private struct ComparisonGeocoding: ReverseGeocodingPort {
    func countryCode(at coordinate: Coordinate) async throws -> ISOCountryCode? { nil }
}

private struct ComparisonTariffs: PersonalTariffRepository {
    func save(_ tariff: PersonalTariff) async throws {}
    func fetch(id: PersonalTariffID) async throws -> PersonalTariff? { nil }
    func fetchAll() async throws -> [PersonalTariff] { [] }
    func delete(id: PersonalTariffID) async throws {}
}

private struct ComparisonCountryPolicies: CountryChargingPolicyRepository {
    func save(_ policy: CountryChargingPolicy) async throws {}
    func fetch(id: CountryChargingPolicyID) async throws -> CountryChargingPolicy? { nil }
    func fetchAll() async throws -> [CountryChargingPolicy] { [] }
    func delete(id: CountryChargingPolicyID) async throws {}
}

@MainActor
private func comparisonWaitUntil(_ condition: @escaping @MainActor () async -> Bool) async {
    for _ in 0..<1_000 {
        if await condition() { return }
        await Task.yield()
    }
    Issue.record("Timed out waiting for asynchronous state change")
}
