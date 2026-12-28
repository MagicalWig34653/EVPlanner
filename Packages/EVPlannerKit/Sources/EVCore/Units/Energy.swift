/// An amount of energy. Canonically stored in watt-hours.
public struct Energy: Sendable, Codable, Hashable, Comparable {
    public let wattHours: Double

    public init(wattHours: Double) {
        self.wattHours = wattHours
    }

    public static func kilowattHours(_ value: Double) -> Energy {
        Energy(wattHours: value * 1000)
    }

    public var kilowattHours: Double { wattHours / 1000 }

    public static func < (lhs: Energy, rhs: Energy) -> Bool {
        lhs.wattHours < rhs.wattHours
    }
}

extension Energy: AdditiveArithmetic {
    public static var zero: Energy { Energy(wattHours: 0) }

    public static func + (lhs: Energy, rhs: Energy) -> Energy {
        Energy(wattHours: lhs.wattHours + rhs.wattHours)
    }

    public static func - (lhs: Energy, rhs: Energy) -> Energy {
        Energy(wattHours: lhs.wattHours - rhs.wattHours)
    }
}

public extension Energy {
    static prefix func - (value: Energy) -> Energy {
        Energy(wattHours: -value.wattHours)
    }

    static func * (lhs: Energy, rhs: Double) -> Energy {
        Energy(wattHours: lhs.wattHours * rhs)
    }

    static func * (lhs: Double, rhs: Energy) -> Energy {
        rhs * lhs
    }

    static func / (lhs: Energy, rhs: Double) -> Energy {
        Energy(wattHours: lhs.wattHours / rhs)
    }

    /// Ratio between two energy amounts, e.g. state-of-charge fraction.
    static func / (lhs: Energy, rhs: Energy) -> Double {
        lhs.wattHours / rhs.wattHours
    }
}
