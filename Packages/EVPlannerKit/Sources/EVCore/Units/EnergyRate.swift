/// A consumption rate: energy per distance travelled. Canonically Wh/km,
/// matching how manufacturer consumption curves are usually published.
public struct EnergyRate: Sendable, Codable, Hashable, Comparable {
    public let wattHoursPerKilometer: Double

    public init(wattHoursPerKilometer: Double) {
        self.wattHoursPerKilometer = wattHoursPerKilometer
    }

    public static func < (lhs: EnergyRate, rhs: EnergyRate) -> Bool {
        lhs.wattHoursPerKilometer < rhs.wattHoursPerKilometer
    }
}

public extension EnergyRate {
    static func * (lhs: EnergyRate, rhs: Distance) -> Energy {
        Energy(wattHours: lhs.wattHoursPerKilometer * rhs.kilometers)
    }

    static func * (lhs: Distance, rhs: EnergyRate) -> Energy {
        rhs * lhs
    }
}
