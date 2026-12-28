import SwiftUI
import EVCore

public struct MoneyFormatter: Sendable {
    public init() {}

    public func string(from money: Money, locale: Locale = .autoupdatingCurrent) -> String {
        // `Money` stores integer minor units (e.g. cents) per its own
        // 100-minor-units-per-major-unit convention; converting to a
        // `Decimal` major-unit amount only for display, never for arithmetic.
        let majorUnits = Decimal(money.minorUnits) / 100
        return majorUnits.formatted(
            .currency(code: money.currency.raw).locale(locale)
        )
    }

    public func string(from range: ClosedRange<Money>, locale: Locale = .autoupdatingCurrent) -> String {
        "\(string(from: range.lowerBound, locale: locale))–\(string(from: range.upperBound, locale: locale))"
    }
}
