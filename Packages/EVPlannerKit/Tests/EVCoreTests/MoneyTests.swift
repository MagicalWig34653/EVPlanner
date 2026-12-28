import Foundation
import Testing
@testable import EVCore

@Suite("Money")
struct MoneyTests {
    private let eur = CurrencyCode(raw: "EUR")
    private let chf = CurrencyCode(raw: "CHF")

    @Test func sameCurrencyArithmeticUsesMinorUnits() throws {
        let lhs = Money(minorUnits: 1_250, currency: eur)
        let rhs = Money(minorUnits: 275, currency: eur)

        #expect(lhs + rhs == Money(minorUnits: 1_525, currency: eur))
        #expect(lhs - rhs == Money(minorUnits: 975, currency: eur))
        #expect(try lhs.adding(rhs) == Money(minorUnits: 1_525, currency: eur))
        #expect(try lhs.subtracting(rhs) == Money(minorUnits: 975, currency: eur))
    }

    @Test func throwingArithmeticReportsCurrencyMismatch() {
        let euros = Money(minorUnits: 100, currency: eur)
        let francs = Money(minorUnits: 100, currency: chf)
        let expected = CurrencyMismatchError(lhs: eur, rhs: chf)

        #expect(throws: expected) { try euros.adding(francs) }
        #expect(throws: expected) { try euros.subtracting(francs) }
    }

    @Test func comparableOrdersValuesWithinCurrency() {
        #expect(Money(minorUnits: 99, currency: eur) < Money(minorUnits: 100, currency: eur))
        #expect(Money(minorUnits: 100, currency: eur) >= Money(minorUnits: 100, currency: eur))
    }

    @Test func decimalFactoryRoundsHalfwayAwayFromZero() {
        #expect(Money(amount: Decimal(string: "12.345")!, currency: eur).minorUnits == 1_235)
        #expect(Money(amount: Decimal(string: "-12.345")!, currency: eur).minorUnits == -1_235)
    }
}
