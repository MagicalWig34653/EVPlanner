import SwiftUI

public struct EVErrorStateView: View {
    private let title: String
    private let message: String
    private let retryTitle: String
    private let retryAction: (() -> Void)?

    public init(
        title: String? = nil,
        message: String,
        retryTitle: String? = nil,
        retryAction: (() -> Void)? = nil
    ) {
        self.title = title ?? String(localized: "error.default.title", bundle: .module)
        self.message = message
        self.retryTitle = retryTitle ?? String(localized: "error.retry.title", bundle: .module)
        self.retryAction = retryAction
    }

    public var body: some View {
        VStack(spacing: Spacing.m) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.largeTitle)
                .foregroundStyle(.orange)
                .accessibilityHidden(true)
            Text(title)
                .font(.headline)
                .multilineTextAlignment(.center)
            Text(message)
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            if let retryAction {
                Button(retryTitle, action: retryAction)
                    .buttonStyle(.borderedProminent)
                    .accessibilityHint(String(localized: "error.retry.hint", bundle: .module))
            }
        }
        .frame(maxWidth: .infinity)
        .padding(Spacing.l)
        .accessibilityIdentifier(EVAccessibilityID.State.error.rawValue)
    }
}

#Preview("EVErrorStateView — Light and Dark") {
    VStack {
        EVErrorStateView(
            message: String(localized: "Route information is unavailable.", bundle: .module),
            retryAction: {}
        )
            .environment(\.colorScheme, .light)
        EVErrorStateView(
            title: String(localized: "Using cached data", bundle: .module),
            message: String(localized: "Live charger status could not be refreshed.", bundle: .module)
        )
            .environment(\.colorScheme, .dark)
    }
}
