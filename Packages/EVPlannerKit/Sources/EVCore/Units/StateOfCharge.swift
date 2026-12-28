/// A battery state of charge, as a percentage.
///
/// Canonically 0...100, but the type itself does not enforce that range:
/// domain services must detect and report an out-of-range result (e.g. a
/// consumption estimate that would drive charge below 0%) explicitly, never
/// silently clamp it away (`docs/Architecture/07-TESTING-STRATEGY.md`).
public struct StateOfCharge: Sendable, Codable, Hashable, Comparable {
    public let percentage: Double

    public init(percentage: Double) {
        self.percentage = percentage
    }

    public static func < (lhs: StateOfCharge, rhs: StateOfCharge) -> Bool {
        lhs.percentage < rhs.percentage
    }
}

extension StateOfCharge: AdditiveArithmetic {
    public static var zero: StateOfCharge { StateOfCharge(percentage: 0) }

    public static func + (lhs: StateOfCharge, rhs: StateOfCharge) -> StateOfCharge {
        StateOfCharge(percentage: lhs.percentage + rhs.percentage)
    }

    public static func - (lhs: StateOfCharge, rhs: StateOfCharge) -> StateOfCharge {
        StateOfCharge(percentage: lhs.percentage - rhs.percentage)
    }
}

public extension StateOfCharge {
    /// The state of charge that `energy` represents out of a battery of `capacity`.
    /// `.zero` when capacity is non-positive (rather than dividing by zero).
    static func fraction(of energy: Energy, ofCapacity capacity: Energy) -> StateOfCharge {
        guard capacity.wattHours > 0 else { return .zero }
        return StateOfCharge(percentage: (energy / capacity) * 100)
    }
}

public extension Energy {
    /// The energy amount corresponding to `soc` of a battery of `capacity`.
    static func corresponding(to soc: StateOfCharge, ofCapacity capacity: Energy) -> Energy {
        capacity * (soc.percentage / 100)
    }
}
