import SwiftUI

/// A round, floating Glass control for map chrome (recenter-on-location,
/// map-style toggle) that sits directly on the map surface, outside the
/// sheet — `docs/ui/UI_VISION.md`'s "Kartenansicht" keeps the map itself
/// free of permanent UI except these small controls.
public struct EVMapControlButton: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    private let systemImage: String
    private let accessibilityLabel: String
    private let accessibilityIdentifier: String
    private let action: () -> Void

    public init(
        systemImage: String,
        accessibilityLabel: String,
        accessibilityIdentifier: String,
        action: @escaping () -> Void
    ) {
        self.systemImage = systemImage
        self.accessibilityLabel = accessibilityLabel
        self.accessibilityIdentifier = accessibilityIdentifier
        self.action = action
    }

    public var body: some View {
        Group {
            if reduceTransparency {
                buttonLabel
                    .background(.regularMaterial, in: Circle())
            } else {
                buttonLabel
                    .glassEffect(.regular, in: Circle())
            }
        }
        // Pinning the frame again here, not just on `buttonLabel`'s inner
        // `Image`, is required, not redundant: when this view is placed
        // inside a conditionally-rendered `.overlay` (e.g. `AppRootView`'s
        // floating profile button, shown only on compact width), the
        // reported accessibility/hit-test frame was observed shrinking to
        // the SF Symbol glyph's own intrinsic size (~21×21pt) instead of
        // the intended 44×44pt touch target - a real UI-test failure caught
        // this (`testProfileButtonOpensProfileSheet`: the button existed at
        // the right position but tapping it never opened Profile, because
        // the tap landed inside the shrunk frame's bounds but the
        // underlying interactive region no longer matched it). A sibling
        // control (`EVMapControlMenu`, placed unconditionally) was
        // unaffected, which is why this was not caught earlier.
        .frame(width: 44, height: 44)
        .contentShape(.rect)
        // `.accessibilityElement(children: .ignore)` is required here, not
        // optional polish: without it, this button's own `.accessibilityLabel`/
        // `.accessibilityIdentifier` do not reliably attach to a single
        // queryable element and can instead be shadowed by an ancestor's
        // identifier (observed empirically via a UI-test accessibility-tree
        // dump during the map-first shell integration — every descendant of
        // a composite view carrying its own `.accessibilityIdentifier`
        // inherited that ancestor's identifier instead of its own).
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier(accessibilityIdentifier)
    }

    private var buttonLabel: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.title3.weight(.semibold))
                .frame(width: 44, height: 44)
        }
        .buttonStyle(.plain)
    }
}

#Preview("EVMapControlButton — Light and Dark") {
    HStack(spacing: Spacing.m) {
        EVMapControlButton(systemImage: "location.fill", accessibilityLabel: "My location", accessibilityIdentifier: "preview.location") {}
            .environment(\.colorScheme, .light)
        EVMapControlButton(systemImage: "map", accessibilityLabel: "Map style", accessibilityIdentifier: "preview.mapStyle") {}
            .environment(\.colorScheme, .dark)
    }
    .padding(Spacing.m)
}
