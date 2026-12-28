import SwiftUI

/// Wraps content in a Liquid Glass surface (ADR-0025: iOS/macOS 26 minimum,
/// so `.glassEffect` needs no `@available` gating), falling back to a plain
/// material fill when the user has Reduce Transparency enabled — Glass's
/// translucency is a decorative effect, and Reduce Transparency is the
/// system's explicit request to remove decorative translucency, not merely
/// dim it.
public struct EVGlassContainer<Content: View>: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    private let cornerRadius: CGFloat
    private let content: Content

    public init(cornerRadius: CGFloat = Radius.sheet, @ViewBuilder content: () -> Content) {
        self.cornerRadius = cornerRadius
        self.content = content()
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        if reduceTransparency {
            content
                .background(.regularMaterial, in: shape)
        } else {
            content
                .glassEffect(.regular, in: shape)
        }
    }
}

#Preview("EVGlassContainer — Light and Dark") {
    VStack(spacing: Spacing.l) {
        EVGlassContainer {
            Text("Glass surface")
                .padding(Spacing.l)
        }
        .environment(\.colorScheme, .light)

        EVGlassContainer {
            Text("Glass surface")
                .padding(Spacing.l)
        }
        .environment(\.colorScheme, .dark)
    }
    .padding(Spacing.m)
}
