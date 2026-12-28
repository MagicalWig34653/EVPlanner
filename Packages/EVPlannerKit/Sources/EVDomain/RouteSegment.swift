import EVCore

public struct RouteSegment: Sendable, Codable, Hashable {
    public let polyline: Polyline
    public let distance: Distance
    public let expectedSpeed: Speed
    public let elevationDelta: Distance?
    public let ambientTemperature: Temperature?
    public let energyEstimate: EnergyEstimate?

    public init(
        polyline: Polyline,
        distance: Distance,
        expectedSpeed: Speed,
        elevationDelta: Distance? = nil,
        ambientTemperature: Temperature? = nil,
        energyEstimate: EnergyEstimate? = nil
    ) {
        self.polyline = polyline
        self.distance = distance
        self.expectedSpeed = expectedSpeed
        self.elevationDelta = elevationDelta
        self.ambientTemperature = ambientTemperature
        self.energyEstimate = energyEstimate
    }

    /// Adapts this route segment to the Slice-1 energy estimator's input.
    public func drivingSegment() -> DrivingSegment {
        DrivingSegment(
            distance: distance,
            expectedSpeed: expectedSpeed,
            elevationDelta: elevationDelta,
            ambientTemperature: ambientTemperature
        )
    }
}
