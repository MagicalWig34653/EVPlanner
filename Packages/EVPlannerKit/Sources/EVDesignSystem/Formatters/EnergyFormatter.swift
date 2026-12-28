import SwiftUI
import EVCore

public struct EnergyFormatter: Sendable {
    public init() {}

    public func string(
        from energy: Energy,
        locale: Locale = .autoupdatingCurrent
    ) -> String {
        guard energy.wattHours.isFinite else { return "—" }
        let number = energy.kilowattHours.formatted(
            .number.precision(.fractionLength(0...1)).locale(locale)
        )
        return "\(number) kWh"
    }
}
