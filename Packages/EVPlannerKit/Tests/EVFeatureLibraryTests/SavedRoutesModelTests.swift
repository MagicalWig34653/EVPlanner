import EVApplication
import EVCore
import EVDomain
import Foundation
import Testing
@testable import EVFeatureLibrary

@Suite("SavedRoutesModel")
@MainActor
struct SavedRoutesModelTests {
    @Test func loadPopulatesPlansNewestFirst() async {
        let older = plan(updatedAt: Date(timeIntervalSince1970: 1_000))
        let newer = plan(updatedAt: Date(timeIntervalSince1970: 2_000))
        let repository = FakePlanRepository(plans: [older, newer])
        let model = SavedRoutesModel(repository: repository)

        #expect(model.state == .idle)
        await model.load()

        #expect(model.state == .loaded)
        #expect(model.plans.map(\.id) == [newer.id, older.id])
        #expect(model.summaries.map(\.id) == [newer.id, older.id])
        #expect(model.summaries.allSatisfy { $0.stopCount == nil && $0.travelTime == nil })
    }

    @Test func loadFailureIsSurfacedAsATypedFailedState() async {
        let repository = FakePlanRepository(plans: [], fetchAllError: RepositoryError.notFound)
        let model = SavedRoutesModel(repository: repository)

        await model.load()

        guard case .failed = model.state else {
            Issue.record("Expected failed state")
            return
        }
    }

    @Test func deleteRemovesThePlanFromLocalStateAfterThePersistedDelete() async {
        let target = plan(updatedAt: Date(timeIntervalSince1970: 1_000))
        let repository = FakePlanRepository(plans: [target])
        let model = SavedRoutesModel(repository: repository)
        await model.load()
        #expect(model.plans.count == 1)

        await model.delete(id: target.id)

        #expect(model.plans.isEmpty)
        #expect(await repository.deletedIDs == [target.id])
    }

    /// Stop-time review finding: a single plan's `fetchRevision` throwing
    /// (a corrupt/legacy revision, a transient persistence error) previously
    /// failed the *entire* list even though `fetchAllPlans()` had already
    /// succeeded - an all-or-nothing regression. That one row must instead
    /// degrade to the date/status fallback while every other row (and
    /// `state`) stays `.loaded`.
    @Test func oneRevisionFetchFailureDegradesOnlyThatRowNotTheWholeList() async {
        let broken = plan(updatedAt: Date(timeIntervalSince1970: 2_000), headRevisionID: TripPlanRevisionID())
        let healthy = plan(updatedAt: Date(timeIntervalSince1970: 1_000))
        let repository = FakePlanRepository(plans: [broken, healthy], failingRevisionID: broken.headRevisionID)
        let model = SavedRoutesModel(repository: repository)

        await model.load()

        #expect(model.state == .loaded)
        #expect(Set(model.plans.map(\.id)) == Set([broken.id, healthy.id]))
        let brokenSummary = model.summaries.first { $0.id == broken.id }
        #expect(brokenSummary?.stopCount == nil)
        #expect(brokenSummary?.travelTime == nil)
    }

    @Test func canStartNavigationReflectsWhetherAUseCaseWasSupplied() {
        let withoutUseCase = SavedRoutesModel(repository: FakePlanRepository(plans: []))
        #expect(withoutUseCase.canStartNavigation == false)
    }

    @Test func aPlanThatStartedSinceTheListWasReadIsNotDeleted() async throws {
        var plan = TripPlan(id: TripPlanID(), status: .planned, isFavorite: false, headRevisionID: nil, vehicleProfileID: VehicleProfileID(), createdAt: .now, updatedAt: .now)
        let repository = FakePlanRepository(plans: [plan])
        let model = SavedRoutesModel(repository: repository)
        await model.load()
        plan = try plan.transitioning(to: .active)
        try await repository.savePlan(plan)

        await model.delete(id: plan.id)

        #expect(try await repository.fetchPlan(id: plan.id) != nil)
        #expect(model.plans.first?.status == .active)
    }

    @Test func startWithoutAUseCaseIsANoOp() async {
        let target = plan(updatedAt: Date(timeIntervalSince1970: 1_000))
        let repository = FakePlanRepository(plans: [target])
        let model = SavedRoutesModel(repository: repository)
        await model.load()

        await model.start(id: target.id)

        #expect(model.state == .loaded)
        #expect(model.plans.map(\.id) == [target.id])
    }

    private func plan(updatedAt: Date, headRevisionID: TripPlanRevisionID? = nil) -> TripPlan {
        TripPlan(
            id: TripPlanID(),
            status: .planned,
            isFavorite: false,
            headRevisionID: headRevisionID,
            vehicleProfileID: VehicleProfileID(),
            createdAt: updatedAt,
            updatedAt: updatedAt
        )
    }
}

private actor FakePlanRepository: TripPlanRepository {
    private var plans: [TripPlanID: TripPlan]
    private let fetchAllError: Error?
    private let failingRevisionID: TripPlanRevisionID?
    private(set) var deletedIDs: [TripPlanID] = []

    init(plans: [TripPlan], fetchAllError: Error? = nil, failingRevisionID: TripPlanRevisionID? = nil) {
        self.plans = Dictionary(uniqueKeysWithValues: plans.map { ($0.id, $0) })
        self.fetchAllError = fetchAllError
        self.failingRevisionID = failingRevisionID
    }

    func savePlan(_ plan: TripPlan) async throws { plans[plan.id] = plan }
    func fetchPlan(id: TripPlanID) async throws -> TripPlan? { plans[id] }
    func fetchAllPlans() async throws -> [TripPlan] {
        if let fetchAllError { throw fetchAllError }
        return Array(plans.values)
    }
    func deletePlan(id: TripPlanID) async throws {
        plans[id] = nil
        deletedIDs.append(id)
    }
    func appendRevision(_ revision: TripPlanRevision) async throws {}
    func fetchRevision(id: TripPlanRevisionID) async throws -> TripPlanRevision? {
        if id == failingRevisionID { throw RepositoryError.notFound }
        return nil
    }
    func fetchRevisions(forPlan planID: TripPlanID) async throws -> [TripPlanRevision] { [] }
}
