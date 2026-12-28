import EVCore
import Foundation
import Testing
@testable import EVDesignSystem

@Suite("Design-system formatters")
struct FormatterTests {
    private let enUS = Locale(identifier: "en_US")
    private let deDE = Locale(identifier: "de_DE")

    @Test func localeGoldens() {
        #expect(DistanceFormatter().string(from: .kilometers(1.234), locale: enUS) == "0.8 mi")
        #expect(DistanceFormatter().string(from: .kilometers(1.234), locale: deDE) == "1,2 km")
        #expect(EnergyFormatter().string(from: .kilowattHours(12.5), locale: enUS) == "12.5 kWh")
        #expect(EnergyFormatter().string(from: .kilowattHours(12.5), locale: deDE) == "12,5 kWh")
        #expect(PowerFormatter().string(from: .kilowatts(125.5), locale: enUS) == "125.5 kW")
        #expect(PowerFormatter().string(from: .kilowatts(125.5), locale: deDE) == "125,5 kW")
        #expect(SpeedFormatter().string(from: .kilometersPerHour(100), locale: enUS) == "62 mph")
        #expect(SpeedFormatter().string(from: .kilometersPerHour(100), locale: deDE) == "100 km/h")
        #expect(StateOfChargeFormatter().string(from: StateOfCharge(percentage: 55.5), locale: enUS) == "56%")
        #expect(StateOfChargeFormatter().string(from: StateOfCharge(percentage: 55.5), locale: deDE) == "56 %")
        #expect(DurationFormatter().string(from: .seconds(5_430), locale: enUS) == "1 hr, 30 min")
        #expect(DurationFormatter().string(from: .seconds(5_430), locale: deDE) == "1 Std., 30 Min.")
        #expect(TemperatureFormatter().string(from: Temperature(celsius: 20), locale: enUS) == "68°F")
        #expect(TemperatureFormatter().string(from: Temperature(celsius: 20), locale: deDE) == "20 °C")
        #expect(MoneyFormatter().string(from: Money(minorUnits: 3_490, currency: CurrencyCode(raw: "EUR")), locale: enUS) == "€34.90")
        // German currency formatting uses U+00A0 (non-breaking space), not a
        // plain space, between the amount and the symbol.
        #expect(MoneyFormatter().string(from: Money(minorUnits: 3_490, currency: CurrencyCode(raw: "EUR")), locale: deDE) == "34,90\u{00A0}€")
    }

    @Test func moneyRangeFormatsBothBounds() {
        let lower = Money(minorUnits: 1_000, currency: CurrencyCode(raw: "EUR"))
        let upper = Money(minorUnits: 2_000, currency: CurrencyCode(raw: "EUR"))
        let range = MoneyFormatter().string(from: lower...upper, locale: enUS)
        #expect(range.contains(MoneyFormatter().string(from: lower, locale: enUS)))
        #expect(range.contains(MoneyFormatter().string(from: upper, locale: enUS)))
    }

    @Test func zeroInputsAreFormatted() {
        let values = [
            DistanceFormatter().string(from: .zero, locale: enUS),
            EnergyFormatter().string(from: .zero, locale: enUS),
            PowerFormatter().string(from: .zero, locale: enUS),
            SpeedFormatter().string(from: .zero, locale: enUS),
            StateOfChargeFormatter().string(from: .zero, locale: enUS),
            DurationFormatter().string(from: .zero, locale: enUS),
            TemperatureFormatter().string(from: Temperature(celsius: 0), locale: enUS),
        ]
        #expect(values.allSatisfy { !$0.isEmpty && $0 != "—" })
    }

    @Test func negativeStateOfChargeIsPreserved() {
        #expect(StateOfChargeFormatter().string(from: StateOfCharge(percentage: -12), locale: enUS) == "-12%")
        #expect(StateOfChargeFormatter().string(from: StateOfCharge(percentage: -12), locale: deDE) == "-12 %")
    }

    @Test func veryLargeFiniteInputsRemainFormatted() {
        let large = 1e12
        let values = [
            DistanceFormatter().string(from: .meters(large), locale: enUS),
            EnergyFormatter().string(from: Energy(wattHours: large), locale: enUS),
            PowerFormatter().string(from: Power(watts: large), locale: enUS),
            SpeedFormatter().string(from: Speed(metersPerSecond: large), locale: enUS),
            StateOfChargeFormatter().string(from: StateOfCharge(percentage: large), locale: enUS),
            DurationFormatter().string(from: .seconds(1_000_000_000), locale: enUS),
            TemperatureFormatter().string(from: Temperature(celsius: large), locale: enUS),
        ]
        #expect(values.allSatisfy { !$0.isEmpty && $0 != "—" })
    }

    @Test(arguments: [Double.nan, Double.infinity, -Double.infinity])
    func nonFiniteValuesUseEmDash(_ value: Double) {
        let values = [
            DistanceFormatter().string(from: .meters(value), locale: enUS),
            EnergyFormatter().string(from: Energy(wattHours: value), locale: enUS),
            PowerFormatter().string(from: Power(watts: value), locale: enUS),
            SpeedFormatter().string(from: Speed(metersPerSecond: value), locale: enUS),
            StateOfChargeFormatter().string(from: StateOfCharge(percentage: value), locale: enUS),
            TemperatureFormatter().string(from: Temperature(celsius: value), locale: enUS),
        ]
        #expect(values.allSatisfy { $0 == "—" })
    }
}
