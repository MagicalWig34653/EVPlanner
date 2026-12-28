import SwiftUI

/// A generic chevron-trailing navigation row — the profile IA's section
/// entries (Vehicles, Charging settings, Saved routes, …) and saved-route
/// list rows (`docs/ui/UI_VISION.md`'s "Profilbereich"/"Gespeicherte
/// Routen"). Wrap in a `Button`/`NavigationLink` at the call site; this view
/// only renders the row's content.
public struct EVDisclosureRow: View {
    private let title: String
    private let subtitle: String?
    private let systemImage: String?
    private let showsChevron: Bool

    /// - Parameter showsChevron: Draw the row's own trailing chevron.
    ///   Pass `false` when the call site already wraps this row in a
    ///   `NavigationLink` presented inside a `List`/`Form` — SwiftUI draws
    ///   its own disclosure indicator there, and this row's chevron would
    ///   double up alongside it (review finding: "Profile's Saved Routes
    ///   row shows two chevrons"). Rows wrapped in a plain `Button`
    ///   (`SavedRouteRow`'s tap-to-open) get no such indicator and should
    ///   keep the default `true`.
    public init(_ title: String, subtitle: String? = nil, systemImage: String? = nil, showsChevron: Bool = true) {
        self.title = title
        self.subtitle = subtitle
        self.systemImage = systemImage
        self.showsChevron = showsChevron
    }

    public var body: some View {
        HStack(spacing: Spacing.m) {
            if let systemImage {
                Image(systemName: systemImage)
                    .foregroundStyle(SemanticColor.accent)
                    .frame(width: 24)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(title)
                    .font(Typography.body)
                    .foregroundStyle(SemanticColor.primaryText)
                if let subtitle {
                    Text(subtitle)
                        .font(Typography.caption)
                        .foregroundStyle(SemanticColor.secondaryText)
                }
            }
            Spacer(minLength: Spacing.s)
            if showsChevron {
                Image(systemName: "chevron.forward")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(SemanticColor.secondaryText)
                    .accessibilityHidden(true)
            }
        }
        .frame(minHeight: 44)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

#Preview("EVDisclosureRow — Light and Dark") {
    VStack(spacing: 0) {
        EVDisclosureRow("Vehicles", subtitle: "Model 3 Long Range", systemImage: "car.fill")
        EVDisclosureRow("Saved routes", systemImage: "bookmark")
    }
    .padding(Spacing.m)
    .environment(\.colorScheme, .light)
}
