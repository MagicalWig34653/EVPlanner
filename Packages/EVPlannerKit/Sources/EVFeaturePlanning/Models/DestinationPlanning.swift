import EVCore
import EVDomain
import Foundation

/// Everything a chosen destination sets in motion.
@MainActor
public enum DestinationPlanning {
    /// - Returns: what was planned, needed again to persist the result, or
    ///   `nil` while origin, destination or vehicle is still missing.
    @discardableResult
    public static func start(
        planning: PlanningCanvasModel,
        comparison: RouteComparisonModel,
        preferences: NavigationPreferences
    ) -> (request: RouteRequest, constraint: PlannerConstraint)? {
        guard let origin = planning.selectedOrigin,
              let destination = planning.selectedDestination,
              let vehicleID = planning.selectedVehicleID
        else { return nil }

        let request = RouteRequest(
            origin: Waypoint(coordinate: origin.coordinate, name: origin.name),
            destination: Waypoint(coordinate: destination.coordinate, name: destination.name),
            departureDate: Date(),
            vehicleProfileID: vehicleID,
            avoidsTolls: preferences.avoidsTolls,
            avoidsHighways: preferences.avoidsHighways
        )
        let constraint = PlannerConstraint(
            reserve: preferences.minimumStateOfCharge,
            minimumStationPower: preferences.minimumStationPower
        )
        comparison.plan(request: request, startSoC: planning.startingStateOfCharge, constraint: constraint)
        return (request, constraint)
    }
}
