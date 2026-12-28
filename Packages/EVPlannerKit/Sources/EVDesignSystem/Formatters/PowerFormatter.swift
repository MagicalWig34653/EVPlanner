import SwiftUI
import EVCore

public struct PowerFormatter: Sendable {
    public init() {}

    public func string(
        from power: Power,
        locale: Locale = .autoupdatingCurrent
    ) -> String {
        guard power.watts.isFinite else { return "—" }
        let number = power.kilowatts.formatted(
            .number.precision(.fractionLength(0...1)).locale(locale)
        )
        return "\(number) kW"
    }
}
