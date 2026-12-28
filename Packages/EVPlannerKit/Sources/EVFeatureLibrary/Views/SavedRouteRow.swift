import SwiftUI
import EVDomain
import EVDesignSystem

public struct SavedRouteRow: View {
    private let plan: TripPlan
    private let stopCount: Int?
    private let travelTime: Duration?
    private let onOpen: () -> Void
    private let onStart: (() -> Void)?
    private let onDelete: (() -> Void)?

    public init(plan: TripPlan, stopCount: Int? = nil, travelTime: Duration? = nil, onOpen: @escaping () -> Void, onStart: (() -> Void)?, onDelete: (() -> Void)?) {
        self.plan = plan
        self.stopCount = stopCount
        self.travelTime = travelTime
        self.onOpen = onOpen
        self.onStart = onStart
        self.onDelete = onDelete
    }

    public var body: some View {
        Button(action: onOpen) {
            EVDisclosureRow(title, subtitle: subtitle, systemImage: plan.isFavorite ? "star.fill" : "point.topleft.down.to.point.bottomright.curvepath")
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityValue(subtitle)
        .accessibilityHint(String(localized: "library.open.hint", bundle: .module))
        .accessibilityIdentifier(EVAccessibilityID.Library.row.rawValue)
        .swipeActions(edge: .trailing) {
            if let onDelete {
                Button(role: .destructive, action: onDelete) {
                    Label(String(localized: "library.delete", bundle: .module), systemImage: "trash")
                }
            }
            if let onStart, plan.status == .planned {
                Button(action: onStart) {
                    Label(String(localized: "library.start", bundle: .module), systemImage: "location.fill")
                }
                .tint(.accentColor)
            }
        }
        .contextMenu {
            Button(String(localized: "library.open", bundle: .module), action: onOpen)
            if let onStart, plan.status == .planned { Button(String(localized: "library.start", bundle: .module), action: onStart) }
            if let onDelete { Button(String(localized: "library.delete", bundle: .module), role: .destructive, action: onDelete) }
        }
    }

    private var title: String {
        String(format: String(localized: "library.route.title.format", bundle: .module), locale: .autoupdatingCurrent, plan.updatedAt.formatted(date: .abbreviated, time: .omitted))
    }
    private var subtitle: String {
        if let stopCount, let travelTime {
            return String(format: String(localized: "library.route.metrics.format", bundle: .module), locale: .autoupdatingCurrent, stopCount, DurationFormatter().string(from: travelTime), localizedStatus)
        }
        return String(format: String(localized: "library.route.subtitle.format", bundle: .module), locale: .autoupdatingCurrent, localizedStatus, plan.updatedAt.formatted(date: .omitted, time: .shortened))
    }
    private var localizedStatus: String { Self.statusTitle(plan.status) }

    static func statusTitle(_ status: TripPlan.Status) -> String {
        // Not `String(localized:)`: interpolating there looks up "library.status.%@".
        Bundle.module.localizedString(forKey: "library.status.\(status.rawValue)", value: nil, table: nil)
    }
}

#Preview("SavedRouteRow — Light and Dark") {
    List {
        SavedRouteRow(plan: SavedRoutesFixtures.plan(status: .planned, isFavorite: true), onOpen: {}, onStart: {}, onDelete: {})
        SavedRouteRow(plan: SavedRoutesFixtures.plan(status: .completed), onOpen: {}, onStart: nil, onDelete: {})
    }
    .environment(\.colorScheme, .light)
}
