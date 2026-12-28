import Foundation
import EVCore
import EVDomain
import EVApplication

/// Deterministic fixture data for this module's `#Preview`s.
enum SavedRoutesFixtures {
    static func plan(status: TripPlan.Status = .planned, isFavorite: Bool = false, updatedAt: Date = Date(timeIntervalSince1970: 1_800_000_000)) -> TripPlan {
        TripPlan(
            id: TripPlanID(),
            status: status,
            isFavorite: isFavorite,
            headRevisionID: TripPlanRevisionID(),
            vehicleProfileID: VehicleProfileID(),
            createdAt: updatedAt,
            updatedAt: updatedAt
        )
    }

    static let plans: [TripPlan] = [
        plan(status: .planned, isFavorite: true, updatedAt: Date(timeIntervalSince1970: 1_800_086_400)),
        plan(status: .completed, updatedAt: Date(timeIntervalSince1970: 1_800_000_000)),
        plan(status: .archived, updatedAt: Date(timeIntervalSince1970: 1_799_900_000)),
    ]

    @MainActor
    static func savedRoutesModel(plans: [TripPlan] = plans) -> SavedRoutesModel {
        SavedRoutesModel(repository: PreviewTripPlanRepository(plans: plans))
    }

    @MainActor
    static func emptySavedRoutesModel() -> SavedRoutesModel {
        SavedRoutesModel(repository: PreviewTripPlanRepository(plans: []))
    }
}

private struct PreviewTripPlanRepository: TripPlanRepository {
    let plans: [TripPlan]
    func savePlan(_ plan: TripPlan) async throws {}
    func fetchPlan(id: TripPlanID) async throws -> TripPlan? { plans.first { $0.id == id } }
    func fetchAllPlans() async throws -> [TripPlan] { plans }
    func deletePlan(id: TripPlanID) async throws {}
    func appendRevision(_ revision: TripPlanRevision) async throws {}
    func fetchRevision(id: TripPlanRevisionID) async throws -> TripPlanRevision? { nil }
    func fetchRevisions(forPlan planID: TripPlanID) async throws -> [TripPlanRevision] { [] }
}
