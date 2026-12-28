import Foundation

public struct CurrencyMismatchError: Error, Sendable, Hashable {
    public let lhs: CurrencyCode
    public let rhs: CurrencyCode

    public init(lhs: CurrencyCode, rhs: CurrencyCode) {
        self.lhs = lhs
        self.rhs = rhs
    }
}

public struct Money: Sendable, Codable, Hashable, Comparable {
    public let minorUnits: Int
    public let currency: CurrencyCode

    public init(minorUnits: Int, currency: CurrencyCode) {
        self.minorUnits = minorUnits
        self.currency = currency
    }

    /// Converts a major-unit amount using the app's simplifying assumption that
    /// every currency has 100 minor units, rounding halfway values away from zero.
    public init(amount: Decimal, currency: CurrencyCode) {
        var scaled = amount * 100
        var rounded = Decimal()
        NSDecimalRound(&rounded, &scaled, 0, .plain)
        precondition(
            rounded >= Decimal(Int.min) && rounded <= Decimal(Int.max),
            "Money amount is outside the representable Int range"
        )
        self.init(minorUnits: NSDecimalNumber(decimal: rounded).intValue, currency: currency)
    }

    public func adding(_ other: Money) throws -> Money {
        guard currency == other.currency else {
            throw CurrencyMismatchError(lhs: currency, rhs: other.currency)
        }
        return Money(minorUnits: minorUnits + other.minorUnits, currency: currency)
    }

    public func subtracting(_ other: Money) throws -> Money {
        guard currency == other.currency else {
            throw CurrencyMismatchError(lhs: currency, rhs: other.currency)
        }
        return Money(minorUnits: minorUnits - other.minorUnits, currency: currency)
    }

    /// Callers must check `currency` equality before combining two `Money`
    /// values. A mismatch is a programmer error, mirroring force-unwrap on an
    /// invariant violation elsewhere in the codebase; use `adding(_:)` when it
    /// must instead be handled as runtime data.
    public static func + (lhs: Money, rhs: Money) -> Money {
        precondition(lhs.currency == rhs.currency, "Cannot add Money values in different currencies")
        return Money(minorUnits: lhs.minorUnits + rhs.minorUnits, currency: lhs.currency)
    }

    /// Callers must check `currency` equality before combining two `Money`
    /// values; use `subtracting(_:)` to handle mismatches gracefully.
    public static func - (lhs: Money, rhs: Money) -> Money {
        precondition(lhs.currency == rhs.currency, "Cannot subtract Money values in different currencies")
        return Money(minorUnits: lhs.minorUnits - rhs.minorUnits, currency: lhs.currency)
    }

    /// Comparing different currencies is a programmer error because no exchange
    /// rate is available. Callers must check `currency` equality first.
    public static func < (lhs: Money, rhs: Money) -> Bool {
        precondition(lhs.currency == rhs.currency, "Cannot compare Money values in different currencies")
        return lhs.minorUnits < rhs.minorUnits
    }
}
