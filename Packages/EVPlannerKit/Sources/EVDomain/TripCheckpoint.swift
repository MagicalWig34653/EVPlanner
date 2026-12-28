import EVCore
import Foundation

/// The synced, coarse-grained projection of an `ActiveTrip`'s state, written
/// atomically at every state transition (`03-DOMAIN-MODEL.md`'s `ActiveTrip.state`
/// diagram note; `04-PERSISTENCE-AND-SYNC.md`'s "Why ActiveTrip stays local, and
/// TripCheckpoint is the synced projection"). A second device that opens the same
/// `TripPlan` sees the latest checkpoint and can offer "resume from where the
/// other device left off," without the first device's live `ActiveTrip` ever
/// leaving that device.
///
/// Deliberately scoped to the state machine only, not live navigation progress
/// (coordinate, remaining distance) — `NavigationProgress` needs geo primitives
/// (`Coordinate`) that don't exist until Slice 4, matching the "no work on later
/// slices" scope discipline Slice 1/2 already established. This type carries no
/// independent validation invariant: it is always constructed from an
/// already-valid `ActiveTrip`, which owns its own bounds-checking (Slice 2).
public struct TripCheckpoint: Sendable, Codable, Identifiable, Equatable {
    public let id: TripCheckpointID
    public let tripPlanID: TripPlanID
    public let activeTripID: ActiveTripID
    public let revisionID: TripPlanRevisionID
    public let state: ActiveTrip.State
    public let recordedAt: Date

    public init(
        id: TripCheckpointID = TripCheckpointID(),
        tripPlanID: TripPlanID,
        activeTripID: ActiveTripID,
        revisionID: TripPlanRevisionID,
        state: ActiveTrip.State,
        recordedAt: Date
    ) {
        self.id = id
        self.tripPlanID = tripPlanID
        self.activeTripID = activeTripID
        self.revisionID = revisionID
        self.state = state
        self.recordedAt = recordedAt
    }
}
