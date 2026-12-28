import SwiftUI

public struct EVLoadingStateView: View {
    private let stageLabel: String?

    public init(stageLabel: String? = nil) {
        self.stageLabel = stageLabel
    }

    public var body: some View {
        VStack(spacing: Spacing.m) {
            ProgressView()
                .controlSize(.large)
                .accessibilityHidden(stageLabel != nil)

            if let stageLabel {
                Text(stageLabel)
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(Spacing.l)
        .accessibilityElement(children: stageLabel == nil ? .contain : .combine)
        .accessibilityLabel(
            stageLabel ?? String(localized: "loading.label", bundle: .module)
        )
        .accessibilityIdentifier(EVAccessibilityID.State.loading.rawValue)
    }
}

#Preview("EVLoadingStateView — Light and Dark") {
    VStack {
        EVLoadingStateView(stageLabel: String(localized: "Calculating route…", bundle: .module))
            .environment(\.colorScheme, .light)
        EVLoadingStateView(stageLabel: String(localized: "Estimating energy…", bundle: .module))
            .environment(\.colorScheme, .dark)
    }
}
