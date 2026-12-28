import EVApplication
import EVCore
import EVDomain
import Foundation
import Testing

@Suite("RecordCheckpointUseCase")
struct RecordCheckpointUseCaseTests {
    @Test func recordsTransitionCheckpointAndProgress() async throws {
        let session = ActiveTripSession()
        let trip = recordTrip()
        await session.install(trip)
        let transitions = RecordTransitionRepository(initialTrip: trip)
        let useCase = RecordCheckpointUseCase(tripPlans: RecordPlanRepository(), transitions: transitions, session: session)
        let date = Date(timeIntervalSince1970: 123)
        let progress = NavigationProgress(currentCoordinate: Coordinate(latitude: 1, longitude: 2), distanceRemaining: .kilometers(10), estimatedTimeRemaining: .seconds(600), currentStateOfCharge: StateOfCharge(percentage: 60), updatedAt: date)

        let updated = try await useCase.record(newState: .driving(legIndex: 0), progress: progress, recordedAt: date)

        #expect(updated.state == .driving(legIndex: 0))
        #expect(await transitions.persistedTrip == updated)
        #expect(await transitions.checkpoints.first?.recordedAt == date)
        #expect(await session.currentProgress == progress)
        #expect(await session.currentTrip == updated)
    }

    @Test func noSessionTripIsTypedError() async {
        let useCase = RecordCheckpointUseCase(tripPlans: RecordPlanRepository(), transitions: RecordTransitionRepository(), session: ActiveTripSession())
        await #expect(throws: RecordCheckpointUseCase.RecordCheckpointError.noActiveTrip) {
            try await useCase.record(newState: .driving(legIndex: 0), progress: nil, recordedAt: Date())
        }
    }

    @Test func forbiddenPreparingToChargingIsTypedErrorAndWritesNothing() async {
        let trip = recordTrip()
        let session = ActiveTripSession(); await session.install(trip)
        let transitions = RecordTransitionRepository(initialTrip: trip)
        let stopID = ChargingStopID()
        let useCase = RecordCheckpointUseCase(tripPlans: RecordPlanRepository(), transitions: transitions, session: session)
        await #expect(throws: RecordCheckpointUseCase.RecordCheckpointError.transitionForbidden(.forbidden(from: .preparing, to: .charging(stopID: stopID, legIndex: 0)))) {
            try await useCase.record(newState: .charging(stopID: stopID, legIndex: 0), progress: nil, recordedAt: Date())
        }
        #expect(await transitions.persistedTrip == trip)
        #expect(await transitions.checkpoints.isEmpty)
    }

    /// The direct proof for the Codex-review-found concurrency race: another
    /// caller's transition already landed in persistence (simulated here by
    /// seeding the fake with a DIFFERENT persisted trip than what the
    /// session itself holds), so this call's optimistic check must reject
    /// it as a typed error rather than silently overwriting the other
    /// caller's already-durable write.
    @Test func concurrentPersistedChangeIsTypedErrorAndDoesNotOverwrite() async {
        let trip = recordTrip()
        let session = ActiveTripSession(); await session.install(trip)
        let somebodyElsesWrite = try! trip.transitioning(to: .driving(legIndex: 0))
        let transitions = RecordTransitionRepository(initialTrip: somebodyElsesWrite)
        let useCase = RecordCheckpointUseCase(tripPlans: RecordPlanRepository(), transitions: transitions, session: session)

        await #expect(throws: RecordCheckpointUseCase.RecordCheckpointError.concurrentModification) {
            try await useCase.record(newState: .driving(legIndex: 0), progress: nil, recordedAt: Date())
        }
        #expect(await transitions.persistedTrip == somebodyElsesWrite, "The other caller's already-durable write must survive untouched")
    }
}

private func recordTrip() -> ActiveTrip {
    try! ActiveTrip(id: ActiveTripID(), tripPlanID: TripPlanID(), revisionID: TripPlanRevisionID(), state: .preparing, totalLegCount: 1, pendingRevisionID: nil)
}

private actor RecordTransitionRepository: ActiveTripTransitionRecording {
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

private actor RecordPlanRepository: TripPlanRepository {
    func savePlan(_ plan: TripPlan) {}; func fetchPlan(id: TripPlanID) -> TripPlan? { nil }; func fetchAllPlans() -> [TripPlan] { [] }; func deletePlan(id: TripPlanID) {}
    func appendRevision(_ revision: TripPlanRevision) {}; func fetchRevision(id: TripPlanRevisionID) -> TripPlanRevision? { nil }; func fetchRevisions(forPlan planID: TripPlanID) -> [TripPlanRevision] { [] }
}
