import EVCore
import EVDomain

/// CRUD for `TripPlan` plus its append-only revision history (`SyncedStore`,
/// ADR-0006). `appendRevision` — not `saveRevision`/`updateRevision` — names the
/// append-only invariant at the port level: a conforming implementation must
/// never update an existing revision, only insert a new one. Implemented by
/// `EVPersistence`.
public protocol TripPlanRepository: Sendable {
    func savePlan(_ plan: TripPlan) async throws
    func fetchPlan(id: TripPlanID) async throws -> TripPlan?
    func fetchAllPlans() async throws -> [TripPlan]
    func deletePlan(id: TripPlanID) async throws

    func appendRevision(_ revision: TripPlanRevision) async throws
    func fetchRevision(id: TripPlanRevisionID) async throws -> TripPlanRevision?
    func fetchRevisions(forPlan planID: TripPlanID) async throws -> [TripPlanRevision]
}
