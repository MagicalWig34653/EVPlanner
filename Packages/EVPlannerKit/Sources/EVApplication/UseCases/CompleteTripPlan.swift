import EVCore
import EVDomain

extension TripPlanRepository {
    /// Closes the plan of a trip that is over. A no-op for a plan that is not active.
    /// Leaves `updatedAt` alone: the saved routes list titles each route by it.
    func completePlan(id: TripPlanID) async throws {
        guard let plan = try await fetchPlan(id: id),
              let completed = try? plan.transitioning(to: .completed)
        else { return }
        try await savePlan(completed)
    }
}
