import SwiftUI

/// The route-summary sheet's primary action ("Los" — `docs/ui/UI_VISION.md`
/// Bottom Sheet state 2) and any full-width secondary action. Full-width and
/// at least 44pt tall to meet the minimum touch-target size.
public struct EVProminentActionButton: View {
    private let title: String
    private let systemImage: String?
    private let isProminent: Bool
    private let action: () -> Void

    public init(
        _ title: String,
        systemImage: String? = nil,
        isProminent: Bool = true,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.systemImage = systemImage
        self.isProminent = isProminent
        self.action = action
    }

    public var body: some View {
        // `.glassProminent`/`.glass` are two distinct concrete `ButtonStyle`
        // types, so a ternary picking between them cannot type-check — the
        // branch itself, not just the modifier argument, has to differ.
        if isProminent {
            label.buttonStyle(.glassProminent)
        } else {
            label.buttonStyle(.glass)
        }
    }

    private var label: some View {
        Button(action: action) {
            Label {
                Text(title)
            } icon: {
                if let systemImage {
                    Image(systemName: systemImage)
                }
            }
            .font(Typography.headline)
            .frame(maxWidth: .infinity, minHeight: 44)
        }
    }
}

#Preview("EVProminentActionButton — Light and Dark") {
    VStack(spacing: Spacing.m) {
        EVProminentActionButton("Go", systemImage: "arrow.triangle.turn.up.right.circle.fill") {}
        EVProminentActionButton("Save route", systemImage: "bookmark", isProminent: false) {}
    }
    .padding(Spacing.m)
    .environment(\.colorScheme, .light)
}
