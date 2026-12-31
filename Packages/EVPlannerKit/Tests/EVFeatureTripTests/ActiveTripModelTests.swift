import Foundation
import Testing
import EVApplication
import EVCore
import EVDomain
@testable import EVFeatureTrip

@Suite("ActiveTripModel")
@MainActor
struct ActiveTripModelTests {
    @Test func emptySessionInitiallyProducesNoActiveTrip() async {
        let fixture = TripModelFixture()
        let model = fixture.model()
        await tripWaitUntil { model.state == .noActiveTrip }
        #expect(model.state == .noActiveTrip)
    }

    @Test func sessionInstallPublishesTripAndProgress() async {
        let fixture = TripModelFixture()
        let model = fixture.model()
        await fixture.session.install(fixture.drivingTrip, progress: fixture.progress)
        await tripWaitUntil { model.state == .active(fixture.drivingTrip, fixture.progress) }
        #expect(model.state == .active(fixture.drivingTrip, fixture.progress))
    }

    @Test func allTypedFailuresHaveDistinctLocalizedMessages() {
        let start: [StartNavigationUseCase.StartNavigationError] = [
            .tripPlanNotFound, .noFrozenPlanAttached,
            .planStartFailed(.planNotPlanned(status: .draft)),
            .planStartFailed(.noHeadRevision), .planStartFailed(.invalidLegCount(0)),
            .planTransitionFailed(.forbidden(from: .draft, to: .active)), .tripAlreadyRunning,
        ]
        let checkpoint: [RecordCheckpointUseCase.RecordCheckpointError] = [
            .noActiveTrip,
            .transitionForbidden(.forbidden(from: .arrived, to: .abandoned)),
        ]
        let replan: [ReplanFromCheckpointUseCase.ReplanError] = [
            .noActiveTrip, .originalRevisionNotFound, .noFrozenPlanOnOriginalRevision,
            .planningFailed(.vehicleProfileNotFound), .planningFailed(.noRouteFound),
        ]
        let messages = start.map(ActiveTripModel.message(for:))
            + checkpoint.map(ActiveTripModel.message(for:))
            + replan.map(ActiveTripModel.message(for:))
        #expect(messages.allSatisfy { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })
        #expect(Set(messages).count == messages.count)
    }

    @Test func pauseAndResumeUseCapturedPausableStateAndWriteCheckpoints() async {
        let fixture = TripModelFixture()
        let model = fixture.model()
        await fixture.session.install(fixture.drivingTrip, progress: fixture.progress)
        await tripWaitUntil { model.state == .active(fixture.drivingTrip, fixture.progress) }

        await model.pause()
        await tripWaitUntil {
            guard case let .active(trip, _) = model.state else { return false }
            return trip.state == .paused(resuming: .driving(legIndex: 0))
        }
        await model.resumeFromPause()
        await tripWaitUntil {
            guard case let .active(trip, _) = model.state else { return false }
            return trip.state == .driving(legIndex: 0)
        }

        let states = await fixture.transitions.checkpoints.map(\.state)
        #expect(states == [.paused(resuming: .driving(legIndex: 0)), .driving(legIndex: 0)])
    }

    @Test func abandonCallsCheckpointUseCase() async {
        let fixture = TripModelFixture()
        let model = fixture.model()
        await fixture.session.install(fixture.drivingTrip, progress: fixture.progress)
        await tripWaitUntil { if case .active = model.state { true } else { false } }
        await model.abandon()
        await tripWaitUntil {
            guard case let .active(trip, _) = model.state else { return false }
            return trip.state == .abandoned
        }
        #expect(await fixture.transitions.checkpoints.last?.state == .abandoned)
    }

    @Test func clearFailureReturnsToNoActiveTripFromAFailedState() async {
        let fixture = TripModelFixture()
        let model = fixture.model()
        await model.start(planID: TripPlanID())
        await tripWaitUntil { if case .failed = model.state { true } else { false } }
        guard case .failed = model.state else {
            Issue.record("Expected a failed state before calling clearFailure()")
            return
        }

        model.clearFailure()

        #expect(model.state == .noActiveTrip)
    }

    /// A refused second start must not hide the trip that keeps running.
    @Test func dismissingARefusedStartReturnsToTheRunningTrip() async {
        let fixture = TripModelFixture()
        let model = fixture.model()
        await fixture.session.install(fixture.drivingTrip, progress: fixture.progress)
        await tripWaitUntil { model.state == .active(fixture.drivingTrip, fixture.progress) }
        await model.start(planID: TripPlanID())
        guard case .failed = model.state else {
            Issue.record("Expected the second start to be refused")
            return
        }

        model.clearFailure()

        #expect(model.state == .active(fixture.drivingTrip, fixture.progress))
    }

    /// Its button reads "continue planning", so it must not reopen the trip.
    @Test func dismissingAnErrorOnAFinishedTripReturnsToPlanning() async {
        let fixture = TripModelFixture()
        let model = fixture.model()
        await fixture.session.install(fixture.drivingTrip, progress: fixture.progress)
        await tripWaitUntil { model.state == .active(fixture.drivingTrip, fixture.progress) }
        await model.abandon()
        await tripWaitUntil {
            if case let .active(trip, _) = model.state { trip.isFinished } else { false }
        }
        model.refuseStart()

        model.clearFailure()

        #expect(model.state == .noActiveTrip)
    }

    @Test func clearFailureIsANoOpOutsideAFailedState() async {
        let fixture = TripModelFixture()
        let model = fixture.model()
        await tripWaitUntil { model.state == .noActiveTrip }

        model.clearFailure()
        #expect(model.state == .noActiveTrip)

        await fixture.session.install(fixture.drivingTrip, progress: fixture.progress)
        await tripWaitUntil { model.state == .active(fixture.drivingTrip, fixture.progress) }

        model.clearFailure()
        #expect(model.state == .active(fixture.drivingTrip, fixture.progress))
    }

    @Test func replanUsesSuppliedCheckpointCoordinateAndCharge() async {
        let fixture = TripModelFixture()
        let model = fixture.model()
        await fixture.session.install(fixture.drivingTrip, progress: fixture.progress)
        await tripWaitUntil { if case .active = model.state { true } else { false } }
        let coordinate = Coordinate(latitude: 52.6, longitude: 13.3)
        let charge = StateOfCharge(percentage: 48)

        await model.replanFromCurrentLocation(coordinate: coordinate, currentSoC: charge)

        await tripWaitUntil { await fixture.directions.lastRequest != nil }
        #expect(await fixture.directions.lastRequest?.origin.coordinate == coordinate)
        #expect(await fixture.transitions.persistedTrip?.revisionID != fixture.drivingTrip.revisionID)
    }
}

private struct TripModelFixture {
    let session = ActiveTripSession()
    let plans: TripModelPlans
    let transitions: TripModelTransitions
    let directions: TripModelDirections
    let vehicles: TripModelVehicles
    let drivingTrip: ActiveTrip
    let progress = NavigationProgress(
        currentCoordinate: Coordinate(latitude: 52.52, longitude: 13.405),
        distanceRemaining: .kilometers(120), estimatedTimeRemaining: .seconds(5_400),
        currentStateOfCharge: StateOfCharge(percentage: 64),
        updatedAt: Date(timeIntervalSince1970: 1_800_000_000)
    )

    init() {
        let planID = TripPlanID()
        let revisionID = TripPlanRevisionID()
        let vehicleID = VehicleProfileID()
        let destination = Coordinate(latitude: 53, longitude: 12)
        let polyline = Polyline(coordinates: [Coordinate(latitude: 52, longitude: 13), destination])
        let route = RouteCandidate(
            polyline: polyline,
            segments: [RouteSegment(polyline: polyline, distance: .kilometers(100), expectedSpeed: .kilometersPerHour(100))],
            expectedTravelTime: .seconds(3_600), trafficAware: true
        )
        let revision = try! TripPlanRevision(
            id: revisionID, planID: planID, revisionNumber: 1, parentRevisionID: nil,
            createdAt: .now, reason: .initialPlan, vehicleProfileID: vehicleID,
            constraint: PlannerConstraint(reserve: StateOfCharge(percentage: 10)),
            route: route, optimizerResult: StopOptimizer.Result(plan: [], infeasible: false, facts: []),
            explanation: PlanExplanation(facts: []), profile: .fastest
        )
        plans = TripModelPlans(revision: revision)
        directions = TripModelDirections(route: route)
        vehicles = TripModelVehicles(profile: ReferenceVehicleCatalog.defaultProfile(id: vehicleID))
        drivingTrip = try! ActiveTrip(
            id: ActiveTripID(), tripPlanID: planID, revisionID: revisionID,
            state: .driving(legIndex: 0), totalLegCount: 1, pendingRevisionID: nil
        )
        transitions = TripModelTransitions(initialTrip: drivingTrip)
    }

    @MainActor func model() -> ActiveTripModel {
        let planner = PlanTripUseCase(
            directions: directions, vehicleProfiles: vehicles,
            corridorCandidates: FindChargingStopCandidatesInCorridorUseCase(stationPort: TripModelStations(), reverseGeocoding: TripModelGeocoder()),
            personalTariffs: TripModelTariffs(), countryChargingPolicies: TripModelPolicies()
        )
        return ActiveTripModel(
            session: session,
            startNavigation: StartNavigationUseCase(tripPlans: plans, transitions: transitions, session: session),
            recordCheckpoint: RecordCheckpointUseCase(tripPlans: plans, transitions: transitions, session: session),
            resumeActiveTrip: ResumeActiveTripUseCase(tripPlans: plans, activeTrips: TripModelActiveTrips(trip: drivingTrip), session: session),
            replanFromCheckpoint: ReplanFromCheckpointUseCase(transitions: transitions, tripPlans: plans, planTrip: planner, session: session)
        )
    }
}

private actor TripModelPlans: TripPlanRepository {
    let revision: TripPlanRevision
    var appended: [TripPlanRevision] = []
    init(revision: TripPlanRevision) { self.revision = revision }
    func savePlan(_ plan: TripPlan) {}
    func fetchPlan(id: TripPlanID) -> TripPlan? { nil }
    func fetchAllPlans() -> [TripPlan] { [] }
    func deletePlan(id: TripPlanID) {}
    func appendRevision(_ revision: TripPlanRevision) { appended.append(revision) }
    func fetchRevision(id: TripPlanRevisionID) -> TripPlanRevision? { id == revision.id ? revision : appended.first { $0.id == id } }
    func fetchRevisions(forPlan planID: TripPlanID) -> [TripPlanRevision] { [revision] + appended }
}

private actor TripModelActiveTrips: ActiveTripRepository {
    let trip: ActiveTrip
    init(trip: ActiveTrip) { self.trip = trip }
    func save(_ trip: ActiveTrip) {}
    func fetch(id: ActiveTripID) -> ActiveTrip? { trip.id == id ? trip : nil }
    func fetchActiveTrip(forPlan planID: TripPlanID) -> ActiveTrip? { trip.tripPlanID == planID ? trip : nil }
    func delete(id: ActiveTripID) {}
}

private actor TripModelTransitions: ActiveTripTransitionRecording {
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

private actor TripModelDirections: DirectionsPort {
    let route: RouteCandidate
    var lastRequest: RouteRequest?
    init(route: RouteCandidate) { self.route = route }
    func route(for request: RouteRequest) -> [RouteCandidate] { lastRequest = request; return [route] }
}

private actor TripModelVehicles: VehicleProfileRepository {
    let profile: VehicleProfile
    init(profile: VehicleProfile) { self.profile = profile }
    func save(_ profile: VehicleProfile) {}
    func fetch(id: VehicleProfileID) -> VehicleProfile? { id == profile.id ? profile : nil }
    func fetchAll() -> [VehicleProfile] { [profile] }
    func delete(id: VehicleProfileID) {}
}

private struct TripModelStations: ChargingStationPort {
    func stations(inCorridor corridor: RouteCorridor, connectors: [ConnectorType]) async throws -> [ChargingStation] { [] }
    func stations(nearby coordinate: Coordinate, radius: Distance, connectors: [ConnectorType]) async throws -> [ChargingStation] { [] }
    func station(id upstreamID: String) async throws -> ChargingStation? { nil }
}
private struct TripModelGeocoder: ReverseGeocodingPort { func countryCode(at coordinate: Coordinate) async throws -> ISOCountryCode? { nil } }
private struct TripModelTariffs: PersonalTariffRepository {
    func save(_ tariff: PersonalTariff) async throws {}; func fetch(id: PersonalTariffID) async throws -> PersonalTariff? { nil }
    func fetchAll() async throws -> [PersonalTariff] { [] }; func delete(id: PersonalTariffID) async throws {}
}
private struct TripModelPolicies: CountryChargingPolicyRepository {
    func save(_ policy: CountryChargingPolicy) async throws {}; func fetch(id: CountryChargingPolicyID) async throws -> CountryChargingPolicy? { nil }
    func fetchAll() async throws -> [CountryChargingPolicy] { [] }; func delete(id: CountryChargingPolicyID) async throws {}
}

@MainActor private func tripWaitUntil(_ condition: @escaping @MainActor () async -> Bool) async {
    for _ in 0..<1_000 {
        if await condition() { return }
        await Task.yield()
    }
    Issue.record("Timed out waiting for asynchronous state change")
}
