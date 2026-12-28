import EVApplication
import EVCore
import EVDomain
import Foundation
import Testing

@Suite("StartNavigationUseCase")
struct StartNavigationUseCaseTests {
    @Test func startsAndPersistsFrozenPlanWithStopCountPlusOneLegs() async throws {
        let fixture = StartFixture(stopCount: 2)
        let useCase = fixture.useCase()

        let trip = try await useCase.start(planID: fixture.plan.id)

        #expect(trip.state == .preparing)
        #expect(trip.totalLegCount == 3)
        #expect(await fixture.plans.savedPlans.first?.status == .active)
        #expect(await fixture.transitions.persistedTrip == trip)
        #expect(await fixture.transitions.checkpoints.first?.state == .preparing)
        #expect(await fixture.session.currentTrip == trip)
    }

    @Test func startsWithZeroStopsYieldsExactlyOneLeg() async throws {
        let fixture = StartFixture(stopCount: 0)
        let trip = try await fixture.useCase().start(planID: fixture.plan.id)
        #expect(trip.totalLegCount == 1)
        #expect(trip.state == .preparing)
    }

    @Test func missingPlanIsTypedError() async {
        let fixture = StartFixture()
        await fixture.plans.removePlan()
        await #expect(throws: StartNavigationUseCase.StartNavigationError.tripPlanNotFound) {
            try await fixture.useCase().start(planID: fixture.plan.id)
        }
    }

    @Test func missingFrozenOptimizerIsTypedError() async {
        let fixture = StartFixture(hasFrozenPlan: false)
        await #expect(throws: StartNavigationUseCase.StartNavigationError.noFrozenPlanAttached) {
            try await fixture.useCase().start(planID: fixture.plan.id)
        }
    }

    /// The direct proof for the Codex-review-found gap: an optimizer result
    /// with no navigable route geometry must not be accepted as a "frozen
    /// plan" just because it has a stop count.
    @Test func optimizerResultWithoutRouteIsTypedError() async {
        let fixture = StartFixture(hasRoute: false)
        await #expect(throws: StartNavigationUseCase.StartNavigationError.noFrozenPlanAttached) {
            try await fixture.useCase().start(planID: fixture.plan.id)
        }
    }

    @Test func missingHeadSurfacesActiveTripStartError() async {
        let fixture = StartFixture(hasHead: false)
        await #expect(throws: StartNavigationUseCase.StartNavigationError.planStartFailed(.noHeadRevision)) {
            try await fixture.useCase().start(planID: fixture.plan.id)
        }
    }

    @Test func forbiddenPlanTransitionIsTypedError() async {
        let fixture = StartFixture(status: .active)
        await #expect(throws: StartNavigationUseCase.StartNavigationError.planTransitionFailed(.forbidden(from: .active, to: .active))) {
            try await fixture.useCase().start(planID: fixture.plan.id)
        }
    }
}

private struct StartFixture {
    let plan: TripPlan
    let revision: TripPlanRevision?
    let plans: StartPlanRepository
    let transitions = StartTransitionRepository()
    let session = ActiveTripSession()

    init(stopCount: Int = 0, hasFrozenPlan: Bool = true, hasRoute: Bool = true, hasHead: Bool = true, status: TripPlan.Status = .planned) {
        let planID = TripPlanID()
        let revisionID = TripPlanRevisionID()
        let vehicleID = VehicleProfileID()
        plan = TripPlan(id: planID, status: status, isFavorite: false, headRevisionID: hasHead ? revisionID : nil, vehicleProfileID: vehicleID, createdAt: Date(), updatedAt: Date())
        revision = hasHead ? try! TripPlanRevision(
            id: revisionID, planID: planID, revisionNumber: 1, parentRevisionID: nil,
            createdAt: Date(), reason: .initialPlan, vehicleProfileID: vehicleID,
            constraint: PlannerConstraint(reserve: StateOfCharge(percentage: 10)),
            route: hasFrozenPlan && hasRoute ? startRoute() : nil,
            optimizerResult: hasFrozenPlan ? StopOptimizer.Result(plan: Array(repeating: startStop(), count: stopCount), infeasible: false, facts: []) : nil
        ) : nil
        plans = StartPlanRepository(plan: plan, revision: revision)
    }

    func useCase() -> StartNavigationUseCase {
        StartNavigationUseCase(tripPlans: plans, transitions: transitions, session: session)
    }
}

private func startRoute() -> RouteCandidate {
    let polyline = Polyline(coordinates: [Coordinate(latitude: 52, longitude: 13), Coordinate(latitude: 53, longitude: 13)])
    return RouteCandidate(
        polyline: polyline,
        segments: [RouteSegment(polyline: polyline, distance: .kilometers(100), expectedSpeed: .kilometersPerHour(100))],
        expectedTravelTime: .seconds(3_600), trafficAware: true
    )
}

private func startStop() -> ChargingStopPlan {
    let source = ChargingDataObservation.SourceID(raw: "test")
    let station = ChargingStation(
        id: ChargingSiteID(), coordinate: Coordinate(latitude: 52, longitude: 13),
        operatorIdentity: OrganizationIdentity(id: "operator", displayName: "Operator", role: .chargePointOperator),
        connectors: [ConnectorCapability(connectorType: .ccs, maxPower: .kilowatts(150))],
        observations: [ChargingDataObservation(source: source, upstreamStationID: UUID().uuidString, fetchedAt: Date(), freshness: .fresh, detailURL: nil)],
        identity: ChargingSiteIdentity(confidence: .singleSource, mergedFrom: [source])
    )
    let priceFact = PlanExplanation.Fact(stage: .priceResolution, statement: "unavailable")
    return ChargingStopPlan(
        id: ChargingStopID(), station: station,
        arrivalSoC: StateOfCharge(percentage: 20), departureSoC: StateOfCharge(percentage: 80),
        estimatedDuration: .seconds(600),
        effectivePrice: EffectivePrice(amount: nil, range: nil, source: .providerObservation, confidence: .uncertain, explanation: priceFact),
        reasonSelected: PlanExplanation.Fact(stage: .stopOptimization, statement: "test"), alternatives: []
    )
}

private actor StartPlanRepository: TripPlanRepository {
    var plan: TripPlan?; let revision: TripPlanRevision?; var savedPlans: [TripPlan] = []
    init(plan: TripPlan, revision: TripPlanRevision?) { self.plan = plan; self.revision = revision }
    func removePlan() { plan = nil }
    func savePlan(_ plan: TripPlan) { savedPlans.append(plan) }
    func fetchPlan(id: TripPlanID) -> TripPlan? { plan?.id == id ? plan : nil }
    func fetchAllPlans() -> [TripPlan] { plan.map { [$0] } ?? [] }
    func deletePlan(id: TripPlanID) {}
    func appendRevision(_ revision: TripPlanRevision) {}
    func fetchRevision(id: TripPlanRevisionID) -> TripPlanRevision? { revision?.id == id ? revision : nil }
    func fetchRevisions(forPlan planID: TripPlanID) -> [TripPlanRevision] { revision.map { [$0] } ?? [] }
}

private actor StartTransitionRepository: ActiveTripTransitionRecording {
    private(set) var persistedTrip: ActiveTrip?
    private(set) var checkpoints: [TripCheckpoint] = []

    func recordTransition(_ trip: ActiveTrip, checkpoint: TripCheckpoint, expectingPrevious: ActiveTrip?) throws {
        guard persistedTrip == expectingPrevious else {
            throw ActiveTripTransitionError.staleActiveTrip
        }
        persistedTrip = trip
        checkpoints.append(checkpoint)
    }
}
