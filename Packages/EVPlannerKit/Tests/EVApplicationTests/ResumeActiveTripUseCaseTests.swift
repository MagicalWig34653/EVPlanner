import EVApplication
import EVCore
import EVDomain
import Foundation
import Testing

@Suite("ResumeActiveTripUseCase")
struct ResumeActiveTripUseCaseTests {
    @Test func zeroActivePlansReturnsNil() async throws {
        let useCase = ResumeActiveTripUseCase(tripPlans: ResumePlanRepository(plans: [resumePlan(status: .planned)]), activeTrips: ResumeTripRepository(trip: nil), session: ActiveTripSession())
        #expect(try await useCase.resume() == nil)
    }

    @Test func oneActivePlanInstallsMatchingTrip() async throws {
        let plan = resumePlan(status: .active)
        let trip = try! ActiveTrip(id: ActiveTripID(), tripPlanID: plan.id, revisionID: plan.headRevisionID!, state: .driving(legIndex: 0), totalLegCount: 1, pendingRevisionID: nil)
        let session = ActiveTripSession()
        let resumed = try await ResumeActiveTripUseCase(tripPlans: ResumePlanRepository(plans: [plan]), activeTrips: ResumeTripRepository(trip: trip), session: session).resume()
        #expect(resumed == trip)
        #expect(await session.currentTrip == trip)
    }

    @Test func activePlanWithoutTripReturnsNil() async throws {
        let plan = resumePlan(status: .active)
        let result = try await ResumeActiveTripUseCase(tripPlans: ResumePlanRepository(plans: [plan]), activeTrips: ResumeTripRepository(trip: nil), session: ActiveTripSession()).resume()
        #expect(result == nil)
    }

    @Test func aFailedRepairStillResumesTheRunningTrip() async throws {
        let running = resumePlan(status: .active)
        let stale = resumePlan(status: .active)
        let trip = try ActiveTrip(id: ActiveTripID(), tripPlanID: running.id, revisionID: running.headRevisionID!, state: .driving(legIndex: 0), totalLegCount: 1, pendingRevisionID: nil)
        let plans = ResumePlanRepository(plans: [running, stale], failsToSave: true)

        let resumed = try await ResumeActiveTripUseCase(tripPlans: plans, activeTrips: ResumeTripRepository(trip: trip), session: ActiveTripSession()).resume()

        #expect(resumed == trip)
    }
}

private func resumePlan(status: TripPlan.Status) -> TripPlan {
    TripPlan(id: TripPlanID(), status: status, isFavorite: false, headRevisionID: TripPlanRevisionID(), vehicleProfileID: VehicleProfileID(), createdAt: .now, updatedAt: .now)
}
private actor ResumePlanRepository: TripPlanRepository {
    let plans: [TripPlan]; let failsToSave: Bool
    init(plans: [TripPlan], failsToSave: Bool = false) { self.plans = plans; self.failsToSave = failsToSave }
    func savePlan(_ plan: TripPlan) throws { if failsToSave { throw CancellationError() } }; func fetchPlan(id: TripPlanID) -> TripPlan? { plans.first { $0.id == id } }; func fetchAllPlans() -> [TripPlan] { plans }; func deletePlan(id: TripPlanID) {}
    func appendRevision(_ revision: TripPlanRevision) {}; func fetchRevision(id: TripPlanRevisionID) -> TripPlanRevision? { nil }; func fetchRevisions(forPlan planID: TripPlanID) -> [TripPlanRevision] { [] }
}
private actor ResumeTripRepository: ActiveTripRepository {
    let trip: ActiveTrip?; init(trip: ActiveTrip?) { self.trip = trip }
    func save(_ trip: ActiveTrip) {}; func fetch(id: ActiveTripID) -> ActiveTrip? { trip?.id == id ? trip : nil }; func fetchActiveTrip(forPlan planID: TripPlanID) -> ActiveTrip? { trip?.tripPlanID == planID ? trip : nil }; func delete(id: ActiveTripID) {}
}
