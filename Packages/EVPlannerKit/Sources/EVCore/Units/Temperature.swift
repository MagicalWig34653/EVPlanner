/// An ambient temperature. Canonically stored in Celsius.
public struct Temperature: Sendable, Codable, Hashable, Comparable {
    public let celsius: Double

    public init(celsius: Double) {
        self.celsius = celsius
    }

    public static func fahrenheit(_ value: Double) -> Temperature {
        Temperature(celsius: (value - 32) * 5 / 9)
    }

    public var fahrenheit: Double { celsius * 9 / 5 + 32 }

    public static func < (lhs: Temperature, rhs: Temperature) -> Bool {
        lhs.celsius < rhs.celsius
    }
}
