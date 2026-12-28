import SwiftUI

/// An honest placeholder for a profile-IA section the vision describes but
/// no port/use case backs yet (Navigation defaults, Places, History — see
/// the UI-refactor plan's "volle IA mit ehrlichen Platzhaltern" decision).
/// Never invents functionality; only states what is missing and, optionally,
/// when it is expected.
public struct EVUnavailableSection: View {
    private let title: String
    private let message: String
    private let systemImage: String

    public init(title: String, message: String, systemImage: String = "hourglass") {
        self.title = title
        self.message = message
        self.systemImage = systemImage
    }

    public var body: some View {
        HStack(spacing: Spacing.m) {
            Image(systemName: systemImage)
                .foregroundStyle(SemanticColor.secondaryText)
                .frame(width: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(title)
                    .font(Typography.body)
                    .foregroundStyle(SemanticColor.primaryText)
                Text(message)
                    .font(Typography.caption)
                    .foregroundStyle(SemanticColor.secondaryText)
            }
            Spacer(minLength: 0)
        }
        .frame(minHeight: 44)
        .accessibilityElement(children: .combine)
    }
}

#Preview("EVUnavailableSection — Light and Dark") {
    EVUnavailableSection(
        title: "Navigation defaults",
        message: "Not available yet.",
        systemImage: "location.slash"
    )
    .padding(Spacing.m)
    .environment(\.colorScheme, .light)
}
