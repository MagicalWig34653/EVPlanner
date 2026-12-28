import SwiftUI
import EVCore

public struct StateOfChargeFormatter: Sendable {
    public init() {}

    public func string(
        from stateOfCharge: StateOfCharge,
        locale: Locale = .autoupdatingCurrent
    ) -> String {
        guard stateOfCharge.percentage.isFinite else { return "—" }
        return (stateOfCharge.percentage / 100).formatted(
            .percent.precision(.fractionLength(0)).locale(locale)
        )
    }
}
