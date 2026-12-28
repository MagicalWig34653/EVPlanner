import SwiftUI
import EVCore

public struct TemperatureFormatter: Sendable {
    public init() {}

    public func string(
        from temperature: Temperature,
        locale: Locale = .autoupdatingCurrent
    ) -> String {
        guard temperature.celsius.isFinite else { return "—" }

        let formatter = MeasurementFormatter()
        formatter.locale = locale
        formatter.unitOptions = .naturalScale
        formatter.numberFormatter.maximumFractionDigits = 1
        return formatter.string(
            from: Measurement(value: temperature.celsius, unit: UnitTemperature.celsius)
        )
    }
}
