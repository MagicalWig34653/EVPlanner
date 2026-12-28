/// A length. Canonically stored in meters so no bare `Double` crosses a
/// module boundary (ADR-0004) and unit mixups are caught at compile time.
public struct Distance: Sendable, Codable, Hashable, Comparable {
    public let meters: Double

    public init(meters: Double) {
        self.meters = meters
    }

    public static func meters(_ value: Double) -> Distance {
        Distance(meters: value)
    }

    public static func kilometers(_ value: Double) -> Distance {
        Distance(meters: value * 1000)
    }

    public var kilometers: Double { meters / 1000 }

    public static func < (lhs: Distance, rhs: Distance) -> Bool {
        lhs.meters < rhs.meters
    }
}

extension Distance: AdditiveArithmetic {
    public static var zero: Distance { Distance(meters: 0) }

    public static func + (lhs: Distance, rhs: Distance) -> Distance {
        Distance(meters: lhs.meters + rhs.meters)
    }

    public static func - (lhs: Distance, rhs: Distance) -> Distance {
        Distance(meters: lhs.meters - rhs.meters)
    }
}

public extension Distance {
    static prefix func - (value: Distance) -> Distance {
        Distance(meters: -value.meters)
    }

    static func * (lhs: Distance, rhs: Double) -> Distance {
        Distance(meters: lhs.meters * rhs)
    }

    static func * (lhs: Double, rhs: Distance) -> Distance {
        rhs * lhs
    }

    /// Distance covered at a constant `speed` sustained for `duration`.
    static func covered(at speed: Speed, over duration: Duration) -> Distance {
        Distance(meters: speed.metersPerSecond * duration.seconds)
    }
}
