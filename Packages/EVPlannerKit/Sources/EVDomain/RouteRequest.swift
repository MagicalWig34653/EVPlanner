import EVCore
import Foundation

public struct RouteRequest: Sendable, Codable, Hashable {
    public let origin: Waypoint
    public let destination: Waypoint
    public let waypoints: [Waypoint]
    public let departureDate: Date
    public let vehicleProfileID: VehicleProfileID

    /// Route-preference overrides from `NavigationPreferences`
    /// (`UserPreferences`). `RouteRequest` is never persisted (no
    /// `EVPersistence` record encodes it — only the resulting
    /// `RouteCandidate`/`PlannerConstraint` are stored on a `TripPlanRevision`),
    /// so these default to `false` with no schema-compatibility concern.
    public let avoidsTolls: Bool
    public let avoidsHighways: Bool

    public init(
        origin: Waypoint,
        destination: Waypoint,
        waypoints: [Waypoint] = [],
        departureDate: Date,
        vehicleProfileID: VehicleProfileID,
        avoidsTolls: Bool = false,
        avoidsHighways: Bool = false
    ) {
        self.origin = origin
        self.destination = destination
        self.waypoints = waypoints
        self.departureDate = departureDate
        self.vehicleProfileID = vehicleProfileID
        self.avoidsTolls = avoidsTolls
        self.avoidsHighways = avoidsHighways
    }
}
