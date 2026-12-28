import SwiftUI
import EVCore

public struct DurationFormatter: Sendable {
    public init() {}

    public func string(
        from duration: Duration,
        locale: Locale = .autoupdatingCurrent
    ) -> String {
        duration.formatted(
            .units(
                allowed: [.hours, .minutes, .seconds],
                width: .abbreviated,
                maximumUnitCount: 2
            )
            .locale(locale)
        )
    }
}
