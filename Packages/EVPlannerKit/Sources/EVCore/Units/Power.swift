/// A rate of energy transfer. Canonically stored in watts.
public struct Power: Sendable, Codable, Hashable, Comparable {
    public let watts: Double

    public init(watts: Double) {
        self.watts = watts
    }

    public static func kilowatts(_ value: Double) -> Power {
        Power(watts: value * 1000)
    }

    public var kilowatts: Double { watts / 1000 }

    public static func < (lhs: Power, rhs: Power) -> Bool {
        lhs.watts < rhs.watts
    }
}

extension Power: AdditiveArithmetic {
    public static var zero: Power { Power(watts: 0) }

    public static func + (lhs: Power, rhs: Power) -> Power {
        Power(watts: lhs.watts + rhs.watts)
    }

    public static func - (lhs: Power, rhs: Power) -> Power {
        Power(watts: lhs.watts - rhs.watts)
    }
}

public extension Power {
    /// Energy delivered by sustaining this power for `duration`.
    func energy(over duration: Duration) -> Energy {
        Energy(wattHours: watts * duration.seconds / 3600)
    }
}
