import EVApplication
import EVCore
import EVDomain
import Foundation
import Testing

@Suite("ReplanFromCheckpointUseCase")
struct ReplanFromCheckpointUseCaseTests {
    @Test func replansFromCoordinateAppendsRevisionAndRebindsTrip() async throws {
        let fixture = ReplanFixture()
        await fixture.session.install(fixture.trip)

        let revision = try await fixture.useCase().replan(currentCoordinate: fixture.current, currentSoC: StateOfCharge(percentage: 70), asOf: fixture.now)

        #expect(revision.parentRevisionID == fixture.revision.id)
        #expect(revision.reason == .checkpointResume)
        #expect(revision.profile?.id == fixture.revision.profile?.id)
        #expect(revision.createdAt == fixture.now)
        #expect(await fixture.plans.appended == [revision])
        #expect(await fixture.transitions.persistedTrip?.revisionID == revision.id)
        #expect(await fixture.transitions.persistedTrip?.state == .driving(legIndex: 0))
        #expect(await fixture.session.currentTrip?.revisionID == revision.id)
        #expect(await fixture.directions.lastRequest?.origin.coordinate == fixture.current)
        #expect(await fixture.directions.lastRequest?.destination.coordinate == fixture.destination)
        #expect(await fixture.directions.lastRequest?.waypoints == [])
    }

    @Test func noActiveTripIsTypedError() async {
        let fixture = ReplanFixture()
        await #expect(throws: ReplanFromCheckpointUseCase.ReplanError.noActiveTrip) {
            try await fixture.useCase().replan(currentCoordinate: fixture.current, currentSoC: StateOfCharge(percentage: 50), asOf: fixture.now)
        }
    }

    @Test func missingOriginalRevisionIsTypedError() async {
        let fixture = ReplanFixture(repositoryHasRevision: false)
        await fixture.session.install(fixture.trip)
        await #expect(throws: ReplanFromCheckpointUseCase.ReplanError.originalRevisionNotFound) {
            try await fixture.useCase().replan(currentCoordinate: fixture.current, currentSoC: StateOfCharge(percentage: 50), asOf: fixture.now)
        }
    }

    @Test func missingFrozenRouteIsTypedError() async {
        let fixture = ReplanFixture(hasRoute: false)
        await fixture.session.install(fixture.trip)
        await #expect(throws: ReplanFromCheckpointUseCase.ReplanError.noFrozenPlanOnOriginalRevision) {
            try await fixture.useCase().replan(currentCoordinate: fixture.current, currentSoC: StateOfCharge(percentage: 50), asOf: fixture.now)
        }
    }

    @Test func typedPlanningFailureIsWrapped() async {
        let fixture = ReplanFixture(hasVehicle: false)
        await fixture.session.install(fixture.trip)
        await #expect(throws: ReplanFromCheckpointUseCase.ReplanError.planningFailed(.vehicleProfileNotFound)) {
            try await fixture.useCase().replan(currentCoordinate: fixture.current, currentSoC: StateOfCharge(percentage: 50), asOf: fixture.now)
        }
    }
}

private struct ReplanFixture {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let current = Coordinate(latitude: 52.5, longitude: 13.2)
    let destination = Coordinate(latitude: 53, longitude: 12)
    let vehicleID = VehicleProfileID()
    let route: RouteCandidate
    let revision: TripPlanRevision
    let trip: ActiveTrip
    let plans: ReplanPlanRepository
    let transitions: ReplanTransitionRepository
    let session = ActiveTripSession()
    let directions: ReplanDirections
    let vehicles: FakeVehicleProfileRepository

    init(hasRoute: Bool = true, repositoryHasRevision: Bool = true, hasVehicle: Bool = true) {
        let polyline = Polyline(coordinates: [Coordinate(latitude: 52, longitude: 13), destination])
        route = RouteCandidate(polyline: polyline, segments: [RouteSegment(polyline: polyline, distance: .kilometers(10), expectedSpeed: .kilometersPerHour(80))], expectedTravelTime: .seconds(600), trafficAware: true)
        let planID = TripPlanID(); let revisionID = TripPlanRevisionID()
        revision = try! TripPlanRevision(id: revisionID, planID: planID, revisionNumber: 1, parentRevisionID: nil, createdAt: now, reason: .initialPlan, vehicleProfileID: vehicleID, constraint: PlannerConstraint(reserve: StateOfCharge(percentage: 10)), route: hasRoute ? route : nil, optimizerResult: hasRoute ? StopOptimizer.Result(plan: [], infeasible: false, facts: []) : nil, explanation: hasRoute ? PlanExplanation(facts: []) : nil, profile: hasRoute ? .cheapest : nil)
        trip = try! ActiveTrip(id: ActiveTripID(), tripPlanID: planID, revisionID: revisionID, state: .driving(legIndex: 0), totalLegCount: 1, pendingRevisionID: nil)
        plans = ReplanPlanRepository(revision: repositoryHasRevision ? revision : nil)
        transitions = ReplanTransitionRepository(initialTrip: trip)
        directions = ReplanDirections(route: route)
        vehicles = FakeVehicleProfileRepository(profiles: hasVehicle ? [ReferenceVehicleCatalog.defaultProfile(id: vehicleID)] : [])
    }

    func useCase() -> ReplanFromCheckpointUseCase {
        let planner = PlanTripUseCase(
            directions: directions,
            vehicleProfiles: vehicles,
            corridorCandidates: FindChargingStopCandidatesInCorridorUseCase(stationPort: ReplanStations(), reverseGeocoding: ReplanGeocoder()),
            personalTariffs: ReplanTariffs(),
            countryChargingPolicies: ReplanPolicies()
        )
        return ReplanFromCheckpointUseCase(transitions: transitions, tripPlans: plans, planTrip: planner, session: session)
    }
}

private actor ReplanDirections: DirectionsPort {
    let route: RouteCandidate; var lastRequest: RouteRequest?
    init(route: RouteCandidate) { self.route = route }
    func route(for request: RouteRequest) -> [RouteCandidate] { lastRequest = request; return [route] }
}
private struct ReplanStations: ChargingStationPort {
    func stations(inCorridor corridor: RouteCorridor, connectors: [ConnectorType]) async throws -> [ChargingStation] { [] }
    func stations(nearby coordinate: Coordinate, radius: Distance, connectors: [ConnectorType]) async throws -> [ChargingStation] { [] }
    func station(id upstreamID: String) async throws -> ChargingStation? { nil }
}
private struct ReplanGeocoder: ReverseGeocodingPort { func countryCode(at coordinate: Coordinate) async throws -> ISOCountryCode? { nil } }
private struct ReplanTariffs: PersonalTariffRepository {
    func save(_ tariff: PersonalTariff) async throws {}; func fetch(id: PersonalTariffID) async throws -> PersonalTariff? { nil }; func fetchAll() async throws -> [PersonalTariff] { [] }; func delete(id: PersonalTariffID) async throws {}
}
private struct ReplanPolicies: CountryChargingPolicyRepository {
    func save(_ policy: CountryChargingPolicy) async throws {}; func fetch(id: CountryChargingPolicyID) async throws -> CountryChargingPolicy? { nil }; func fetchAll() async throws -> [CountryChargingPolicy] { [] }; func delete(id: CountryChargingPolicyID) async throws {}
}
private actor ReplanPlanRepository: TripPlanRepository {
    let revision: TripPlanRevision?; var appended: [TripPlanRevision] = []
    init(revision: TripPlanRevision?) { self.revision = revision }
    func savePlan(_ plan: TripPlan) {}; func fetchPlan(id: TripPlanID) -> TripPlan? { nil }; func fetchAllPlans() -> [TripPlan] { [] }; func deletePlan(id: TripPlanID) {}
    func appendRevision(_ revision: TripPlanRevision) { appended.append(revision) }; func fetchRevision(id: TripPlanRevisionID) -> TripPlanRevision? { revision?.id == id ? revision : nil }; func fetchRevisions(forPlan planID: TripPlanID) -> [TripPlanRevision] { revision.map { [$0] } ?? [] }
}
private actor ReplanTransitionRepository: ActiveTripTransitionRecording {
    private(set) var persistedTrip: ActiveTrip?
    private(set) var checkpoints: [TripCheckpoint] = []

    init(initialTrip: ActiveTrip? = nil) {
        persistedTrip = initialTrip
    }

    func recordTransition(_ trip: ActiveTrip, checkpoint: TripCheckpoint, expectingPrevious: ActiveTrip?) throws {
        guard persistedTrip == expectingPrevious else {
            throw ActiveTripTransitionError.staleActiveTrip
        }
        persistedTrip = trip
        checkpoints.append(checkpoint)
    }
}
