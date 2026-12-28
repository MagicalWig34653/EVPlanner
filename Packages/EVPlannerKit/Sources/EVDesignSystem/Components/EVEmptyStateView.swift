import SwiftUI

public struct EVEmptyStateView: View {
    private let title: String
    private let message: String
    private let systemImage: String

    public init(title: String, message: String, systemImage: String = "tray") {
        self.title = title
        self.message = message
        self.systemImage = systemImage
    }

    public var body: some View {
        VStack(spacing: Spacing.m) {
            Image(systemName: systemImage)
                .font(.largeTitle)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text(title)
                .font(.headline)
                .multilineTextAlignment(.center)
            Text(message)
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(Spacing.l)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(EVAccessibilityID.State.empty.rawValue)
    }
}

#Preview("EVEmptyStateView — Light and Dark") {
    VStack {
        EVEmptyStateView(
            title: String(localized: "No route yet", bundle: .module),
            message: String(localized: "Choose a destination to begin.", bundle: .module),
            systemImage: "map"
        )
            .environment(\.colorScheme, .light)
        EVEmptyStateView(
            title: String(localized: "No saved trips", bundle: .module),
            message: String(localized: "Trips you save will appear here.", bundle: .module)
        )
            .environment(\.colorScheme, .dark)
    }
}
