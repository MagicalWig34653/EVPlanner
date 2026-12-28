import EVDomain
import Foundation

public struct RecordCheckpointUseCase: Sendable {
    public enum RecordCheckpointError: Error, Sendable, Equatable {
        case noActiveTrip
        case transitionForbidden(ActiveTrip.TransitionError)
        /// Another caller changed the session's trip between this call's
        /// read and its write (Codex review, Slice 10 — see
        /// `ActiveTripSession.update(expecting:trip:progress:)`). The
        /// transition itself was never persisted or applied; callers should
        /// re-read the current state and decide whether to retry.
        case concurrentModification
    }

    private let transitions: ActiveTripTransitionRecording
    private let session: ActiveTripSession
    private let tripPlans: TripPlanRepository

    public init(
        tripPlans: TripPlanRepository,
        transitions: ActiveTripTransitionRecording,
        session: ActiveTripSession
    ) {
        self.tripPlans = tripPlans
        self.transitions = transitions
        self.session = session
    }

    public func record(
        newState: ActiveTrip.State,
        progress: NavigationProgress?,
        recordedAt: Date
    ) async throws -> ActiveTrip {
        guard let activeTrip = await session.currentTrip else {
            throw RecordCheckpointError.noActiveTrip
        }

        let updated: ActiveTrip
        do {
            updated = try activeTrip.transitioning(to: newState)
        } catch {
            throw RecordCheckpointError.transitionForbidden(error)
        }

        // Guarded by an optimistic check against the currently-persisted
        // trip (Codex review, Slice 10 — see `ActiveTripTransitionRecording`'s
        // own doc comment for both races this closes: two concurrent
        // callers validating against the same starting trip could
        // otherwise both reach persistence and have whichever wrote second
        // silently overwrite the first, and a failure between the trip save
        // and the checkpoint save is surfaced rather than hidden). Not a
        // single cross-store atomic transaction — see that doc comment for
        // exactly what is and isn't guaranteed (Codex stop-hook review,
        // Slice 10, round 2).
        do {
            try await transitions.recordTransition(
                updated,
                checkpoint: TripCheckpoint(
                    tripPlanID: updated.tripPlanID,
                    activeTripID: updated.id,
                    revisionID: updated.revisionID,
                    state: updated.state,
                    recordedAt: recordedAt
                ),
                expectingPrevious: activeTrip
            )
        } catch is ActiveTripTransitionError {
            throw RecordCheckpointError.concurrentModification
        }

        if updated.isFinished {
            // The ended trip is already durable. Should this save fail, the
            // next `ResumeActiveTripUseCase.resume()` completes the plan.
            try? await tripPlans.completePlan(id: updated.tripPlanID)
        }

        do {
            try await session.update(expecting: activeTrip, trip: updated, progress: progress)
        } catch {
            // `update(expecting:trip:progress:)` is typed-throws
            // (`ActiveTripSession.UpdateError`), so a plain `catch` here is
            // exhaustive on its own — no `is` check needed. The transition
            // is already durable (the persisted write above
            // succeeded); only the in-memory session broadcast lost a
            // separate, narrower race (e.g. a concurrent direct `install`/
            // `update` call outside this use case). Surfacing this
            // distinctly, rather than silently pretending the session
            // reflects `updated`, matches this project's "never silently
            // overwritten" discipline.
            throw RecordCheckpointError.concurrentModification
        }
        return updated
    }
}
