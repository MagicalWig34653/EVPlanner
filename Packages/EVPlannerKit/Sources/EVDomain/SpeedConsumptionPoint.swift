import EVCore

public struct SpeedConsumptionPoint: Sendable, Codable, Hashable {
    public let speed: Speed
    public let consumptionRate: EnergyRate

    public init(speed: Speed, consumptionRate: EnergyRate) {
        self.speed = speed
        self.consumptionRate = consumptionRate
    }
}

extension Array where Element == SpeedConsumptionPoint {
    /// Interpolated consumption rate at `speed`, clamped to the curve's
    /// measured extremes (`PiecewiseLinearInterpolation`). An empty curve
    /// yields a zero rate rather than trapping — callers construct
    /// `VehicleProfile.energyModel.consumptionBySpeed` and are responsible
    /// for it being non-empty for a real vehicle.
    func interpolatedRate(at speed: Speed) -> EnergyRate {
        let points = map { (x: $0.speed.kilometersPerHour, y: $0.consumptionRate.wattHoursPerKilometer) }
        return EnergyRate(
            wattHoursPerKilometer: PiecewiseLinearInterpolation.interpolate(x: speed.kilometersPerHour, points: points)
        )
    }
}
