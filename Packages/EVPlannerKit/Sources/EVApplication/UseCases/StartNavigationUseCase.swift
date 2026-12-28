import EVCore
import EVDomain
import Foundation

public struct StartNavigationUseCase: Sendable {
    public enum StartNavigationError: Error, Sendable, Equatable {
        case tripAlreadyRunning
        case tripPlanNotFound
        case noFrozenPlanAttached
        case planStartFailed(ActiveTrip.StartError)
        case planTransitionFailed(TripPlan.TransitionError)
    }

    private let tripPlans: TripPlanRepository
    private let transitions: ActiveTripTransitionRecording
    private let session: ActiveTripSession

    public init(
        tripPlans: TripPlanRepository,
        transitions: ActiveTripTransitionRecording,
        session: ActiveTripSession
    ) {
        self.tripPlans = tripPlans
        self.transitions = transitions
        self.session = session
    }

    public func start(planID: TripPlanID) async throws -> ActiveTrip {
        guard await session.beginStart() else {
            throw StartNavigationError.tripAlreadyRunning
        }
        do {
            let trip = try await startClaimed(planID: planID)
            await session.endStart()
            return trip
        } catch {
            await session.endStart()
            throw error
        }
    }

    private func startClaimed(planID: TripPlanID) async throws -> ActiveTrip {
        guard let plan = try await tripPlans.fetchPlan(id: planID) else {
            throw StartNavigationError.tripPlanNotFound
        }

        var optimizerResult: StopOptimizer.Result?
        if let headRevisionID = plan.headRevisionID {
            guard let revision = try await tripPlans.fetchRevision(id: headRevisionID) else {
                throw StartNavigationError.noFrozenPlanAttached
            }
            // A frozen plan means a real, navigable route, not merely an
            // optimizer result — `revision.route` is required alongside
            // `optimizerResult` (Codex review, Slice 10: a revision with a
            // stop count but no route geometry previously started
            // navigation anyway, since only `optimizerResult` was checked).
            guard revision.optimizerResult != nil, revision.route != nil else {
                throw StartNavigationError.noFrozenPlanAttached
            }
            optimizerResult = revision.optimizerResult
        }

        // N charging stops divide the trip into N + 1 driving legs. This
        // matches ActiveTrip's valid leg indices, 0..<totalLegCount, including
        // the zero-stop route whose sole origin-to-destination leg is index 0.
        let totalLegCount = optimizerResult.map { $0.plan.count + 1 } ?? 1

        let activePlan: TripPlan
        do {
            activePlan = try plan.transitioning(to: .active)
        } catch {
            throw StartNavigationError.planTransitionFailed(error)
        }

        let activeTrip: ActiveTrip
        do {
            // Use the original planned value: `starting` validates `.planned`,
            // while `activePlan` is the value persisted after that succeeds.
            activeTrip = try ActiveTrip.starting(from: plan, totalLegCount: totalLegCount)
        } catch {
            throw StartNavigationError.planStartFailed(error)
        }

        // Separate persistence operations, trip first: a plan must never be
        // `.active` without its trip, or `ResumeActiveTripUseCase` (which may
        // run in between, or after a crash) would close a trip that never ran.
        // A trip whose plan stayed `.planned` is ignored. `expectingPrevious:
        // nil` because this trip is new.
        try await transitions.recordTransition(
            activeTrip,
            checkpoint: TripCheckpoint(
                tripPlanID: activeTrip.tripPlanID,
                activeTripID: activeTrip.id,
                revisionID: activeTrip.revisionID,
                state: activeTrip.state,
                recordedAt: Date()
            ),
            expectingPrevious: nil
        )
        try await tripPlans.savePlan(activePlan)
        await session.install(activeTrip)
        return activeTrip
    }
}
