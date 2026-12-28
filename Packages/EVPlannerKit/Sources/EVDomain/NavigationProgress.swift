import EVCore
import Foundation

/// Live, in-memory-only navigation state held by `ActiveTripSession`
/// (`EVApplication`) between checkpoint-writing transitions. Never persisted as
/// its own field: `TripCheckpoint` is deliberately scoped to the state-machine
/// snapshot only, not live progress.
///
/// Progress is updated only by explicit use-case calls, never by a continuous
/// background location stream. No `LocationPort` adapter exists yet because the
/// background-location scope and App Review justification remain unresolved.
public struct NavigationProgress: Sendable, Codable, Hashable {
    public let currentCoordinate: Coordinate
    public let distanceRemaining: Distance
    public let estimatedTimeRemaining: Duration
    public let currentStateOfCharge: StateOfCharge
    public let updatedAt: Date

    public init(
        currentCoordinate: Coordinate,
        distanceRemaining: Distance,
        estimatedTimeRemaining: Duration,
        currentStateOfCharge: StateOfCharge,
        updatedAt: Date
    ) {
        self.currentCoordinate = currentCoordinate
        self.distanceRemaining = distanceRemaining
        self.estimatedTimeRemaining = estimatedTimeRemaining
        self.currentStateOfCharge = currentStateOfCharge
        self.updatedAt = updatedAt
    }
}
