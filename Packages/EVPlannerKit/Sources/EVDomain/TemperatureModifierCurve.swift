import EVCore

public struct TemperatureModifierCurve: Sendable, Codable, Hashable {
    public struct Point: Sendable, Codable, Hashable {
        public let temperature: Temperature
        /// Consumption multiplier at this temperature; 1.0 = no change.
        public let multiplier: Double

        public init(temperature: Temperature, multiplier: Double) {
            self.temperature = temperature
            self.multiplier = multiplier
        }
    }

    /// Ordered by ascending temperature.
    public let points: [Point]

    public init(points: [Point]) {
        self.points = points
    }

    /// Interpolated multiplier at `temperature`. Neutral (1.0) when no
    /// points are configured, or when no ambient temperature is known.
    func interpolatedMultiplier(at temperature: Temperature?) -> Double {
        guard let temperature, !points.isEmpty else { return 1.0 }
        let mapped = points.map { (x: $0.temperature.celsius, y: $0.multiplier) }
        return PiecewiseLinearInterpolation.interpolate(x: temperature.celsius, points: mapped)
    }
}
