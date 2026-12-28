/// A velocity. Canonically stored in meters/second (SI); EV consumption data
/// is usually authored in km/h, exposed via the named accessor/factory.
public struct Speed: Sendable, Codable, Hashable, Comparable {
    public let metersPerSecond: Double

    public init(metersPerSecond: Double) {
        self.metersPerSecond = metersPerSecond
    }

    public static func kilometersPerHour(_ value: Double) -> Speed {
        Speed(metersPerSecond: value / 3.6)
    }

    public var kilometersPerHour: Double { metersPerSecond * 3.6 }

    public static let zero = Speed(metersPerSecond: 0)

    public static func < (lhs: Speed, rhs: Speed) -> Bool {
        lhs.metersPerSecond < rhs.metersPerSecond
    }
}

public extension Speed {
    /// Time required to cover `distance` at this constant speed.
    /// `nil` when this speed cannot make progress (zero or negative).
    func duration(toCover distance: Distance) -> Duration? {
        guard metersPerSecond > 0 else { return nil }
        return .seconds(distance.meters / metersPerSecond)
    }
}
