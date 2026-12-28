import EVCore
import EVDomain
import Foundation

/// Turns a `PlanTripUseCase.ProfileResult` into a durable, navigable
/// `TripPlan` (`CLAUDE.md`: "A route and active trip are durable domain
/// objects, not disposable screen state").
///
/// No use case created a `TripPlan` before this one — every existing writer
/// (`StartNavigationUseCase`, `ReplanFromCheckpointUseCase`) only reads or
/// appends to a plan that already exists, because until this UI refactor
/// nothing in the app ever produced the first one. This is the minimum
/// bridge from a planning result to something `StartNavigationUseCase.start(
/// planID:)` can navigate: a `.planned` plan with a `headRevisionID` whose
/// revision carries both `route` and `optimizerResult` (the same pair
/// `StartNavigationUseCase` requires non-nil).
public struct PersistPlannedTripUseCase: Sendable {
    /// `TripPlan.transitioning(to: .planned)` only fails for a plan not in
    /// `.draft`, which cannot happen for a plan this use case just
    /// constructed itself — retained as a typed failure rather than an
    /// assumed-impossible `try!`, matching this codebase's convention of
    /// never asserting invariants it did not just establish in the same call.
    public enum PersistError: Error, Sendable, Equatable {
        case transitionFailed(TripPlan.TransitionError)
    }

    private let tripPlans: TripPlanRepository
    private let clock: ClockProviding

    public init(tripPlans: TripPlanRepository, clock: ClockProviding) {
        self.tripPlans = tripPlans
        self.clock = clock
    }

    @discardableResult
    public func persist(
        request: RouteRequest,
        constraint: PlannerConstraint,
        result: PlanTripUseCase.ProfileResult
    ) async throws -> TripPlan {
        let now = clock.now
        let planID = TripPlanID()

        let revision = try TripPlanRevision(
            id: TripPlanRevisionID(),
            planID: planID,
            revisionNumber: 1,
            parentRevisionID: nil,
            createdAt: now,
            reason: .initialPlan,
            vehicleProfileID: request.vehicleProfileID,
            constraint: constraint,
            route: result.route,
            optimizerResult: result.optimizerResult,
            explanation: result.explanation,
            profile: result.profile
        )

        // Saved as `.draft` first: `TripPlanRevision` requires a `planID` to
        // already exist and `TripPlan.transitioning(to:)` only takes effect
        // on a stored value, so there is no single-step "already-planned"
        // constructor to use instead — this mirrors `StartNavigationUseCase`
        // persisting `TripPlan` and the `ActiveTrip`/`TripCheckpoint` pair as
        // two separate, independently-recoverable writes (ADR-0006).
        let draftPlan = TripPlan(
            id: planID,
            status: .draft,
            isFavorite: false,
            headRevisionID: nil,
            vehicleProfileID: request.vehicleProfileID,
            createdAt: now,
            updatedAt: now
        )
        try await tripPlans.savePlan(draftPlan)
        try await tripPlans.appendRevision(revision)

        var plannedPlan: TripPlan
        do {
            plannedPlan = try draftPlan.transitioning(to: .planned)
        } catch {
            throw PersistError.transitionFailed(error)
        }
        plannedPlan.headRevisionID = revision.id
        plannedPlan.updatedAt = now
        try await tripPlans.savePlan(plannedPlan)
        return plannedPlan
    }
}
