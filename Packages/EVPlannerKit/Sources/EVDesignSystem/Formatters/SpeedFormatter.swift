import SwiftUI
import EVCore

public struct SpeedFormatter: Sendable {
    public init() {}

    public func string(
        from speed: Speed,
        locale: Locale = .autoupdatingCurrent
    ) -> String {
        guard speed.metersPerSecond.isFinite else { return "—" }

        let formatter = MeasurementFormatter()
        formatter.locale = locale
        formatter.unitOptions = .naturalScale
        formatter.numberFormatter.maximumFractionDigits = 0
        return formatter.string(
            from: Measurement(
                value: speed.kilometersPerHour,
                unit: UnitSpeed.kilometersPerHour
            )
        )
    }
}
