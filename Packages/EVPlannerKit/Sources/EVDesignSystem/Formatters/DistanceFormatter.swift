import SwiftUI
import EVCore

public struct DistanceFormatter: Sendable {
    public init() {}

    public func string(
        from distance: Distance,
        locale: Locale = .autoupdatingCurrent
    ) -> String {
        guard distance.meters.isFinite else { return "—" }

        let formatter = MeasurementFormatter()
        formatter.locale = locale
        formatter.unitOptions = .naturalScale
        formatter.numberFormatter.maximumFractionDigits = 1
        return formatter.string(
            from: Measurement(value: distance.kilometers, unit: UnitLength.kilometers)
        )
    }
}
