import EVCore
import EVDomain
import Foundation

public struct ReplanFromCheckpointUseCase: Sendable {
    public enum ReplanError: Error, Sendable, Equatable {
        case noActiveTrip
        case originalRevisionNotFound
        case noFrozenPlanOnOriginalRevision
        case planningFailed(PlanTripUseCase.PlanTripError)
    }

    private let transitions: ActiveTripTransitionRecording
    private let tripPlans: TripPlanRepository
    private let planTrip: PlanTripUseCase
    private let session: ActiveTripSession

    public init(
        transitions: ActiveTripTransitionRecording,
        tripPlans: TripPlanRepository,
        planTrip: PlanTripUseCase,
        session: ActiveTripSession
    ) {
        self.transitions = transitions
        self.tripPlans = tripPlans
        self.planTrip = planTrip
        self.session = session
    }

    public func replan(
        currentCoordinate: Coordinate,
        currentSoC: StateOfCharge,
        asOf now: Date
    ) async throws -> TripPlanRevision {
        guard let activeTrip = await session.currentTrip else {
            throw ReplanError.noActiveTrip
        }
        guard let original = try await tripPlans.fetchRevision(id: activeTrip.revisionID) else {
            throw ReplanError.originalRevisionNotFound
        }
        // Known, accepted approximation (Codex review, Slice 10): the
        // destination is derived from the frozen route's own polyline
        // endpoint, not from the original `RouteRequest.destination`
        // `Waypoint`, because `TripPlanRevision` freezes the resulting
        // `RouteCandidate` (Slice 9), never the request that produced it —
        // adding that would mean a further field on an already-shipped,
        // reviewed type. A provider-snapped route's final coordinate is
        // expected to sit at or extremely close to the real requested
        // destination for any real MapKit-sourced route; this is not
        // proven identical to the original waypoint in the general case.
        // Any intermediate waypoints (amenity/POI stops) from the original
        // request are also not reconstructed here — this slice's scope
        // decision (matching its "no `excludedStationIDs`" boundary) is a
        // replan from the current position straight to the destination,
        // not a full re-derivation of every original constraint.
        guard let originalRoute = original.route,
              let destinationCoordinate = originalRoute.polyline.coordinates.last else {
            throw ReplanError.noFrozenPlanOnOriginalRevision
        }

        let request = RouteRequest(
            origin: Waypoint(coordinate: currentCoordinate),
            destination: Waypoint(coordinate: destinationCoordinate),
            waypoints: [],
            departureDate: now,
            vehicleProfileID: original.vehicleProfileID
        )

        let results: [PlanTripUseCase.ProfileResult]
        do {
            results = try await planTrip.plan(
                request: request,
                startSoC: currentSoC,
                constraint: original.constraint
            ).results
        } catch let error as PlanTripUseCase.PlanTripError {
            throw ReplanError.planningFailed(error)
        }

        // Prefer the frozen profile that produced the original revision. If
        // it is absent or no longer returned, the pipeline's stable first
        // result is the explicit compatibility fallback.
        let chosen = original.profile.flatMap { profile in
            results.first { $0.profile.id == profile.id }
        } ?? results.first
        guard let chosen else {
            // PlanTripUseCase currently returns four results whenever it
            // succeeds. Preserve a typed failure if that contract broadens.
            throw ReplanError.planningFailed(.noRouteFound)
        }

        let revision = try TripPlanRevision(
            id: TripPlanRevisionID(),
            planID: original.planID,
            revisionNumber: original.revisionNumber + 1,
            parentRevisionID: original.id,
            createdAt: now,
            reason: .checkpointResume,
            vehicleProfileID: original.vehicleProfileID,
            constraint: original.constraint,
            route: chosen.route,
            optimizerResult: chosen.optimizerResult,
            explanation: chosen.explanation,
            profile: chosen.profile
        )
        try await tripPlans.appendRevision(revision)

        // This explicit user action rebinds the frozen route AND resets
        // which leg the trip is on: the new plan describes the REMAINING
        // route computed from the current position, with its own charging-
        // stop count, so both `totalLegCount` and `state` must match the
        // new plan, not the old one (Codex review, Slice 10 — see
        // `rebound`'s own doc comment). It never bypasses transition
        // validation for anything else; only this dedicated replan path
        // rebinds the route.
        let newTotalLegCount = chosen.optimizerResult.plan.count + 1
        let reboundTrip = activeTrip.rebound(toRevision: revision.id, totalLegCount: newTotalLegCount)
        // `rebound` changes `state` (resets to `.driving(legIndex: 0)`), so
        // this is a real state-machine transition too, not just a route
        // rebind — it gets the same ordered, guarded trip+checkpoint write
        // (see `ActiveTripTransitionRecording`'s doc comment) every other
        // transition gets, for the same "resume after relaunch" reasons.
        try await transitions.recordTransition(
            reboundTrip,
            checkpoint: TripCheckpoint(
                tripPlanID: reboundTrip.tripPlanID,
                activeTripID: reboundTrip.id,
                revisionID: reboundTrip.revisionID,
                state: reboundTrip.state,
                recordedAt: now
            ),
            expectingPrevious: activeTrip
        )
        await session.update(trip: reboundTrip, progress: nil)
        return revision
    }
}
