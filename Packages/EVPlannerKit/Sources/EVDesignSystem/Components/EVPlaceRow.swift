import SwiftUI

/// Compact Maps-style place row. Callers decide whether it is interactive;
/// this component never implies an action that is not backed by persistence.
public struct EVPlaceRow: View {
    private let title: String
    private let subtitle: String
    private let systemImage: String

    public init(title: String, subtitle: String, systemImage: String) {
        self.title = title
        self.subtitle = subtitle
        self.systemImage = systemImage
    }

    public var body: some View {
        HStack(spacing: Spacing.m) {
            Image(systemName: systemImage)
                .font(.title3)
                .foregroundStyle(SemanticColor.accent)
                .frame(width: 44, height: 44)
                .background(SemanticColor.secondarySurface, in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(title).font(Typography.body).foregroundStyle(SemanticColor.primaryText)
                Text(subtitle).font(Typography.caption).foregroundStyle(SemanticColor.secondaryText)
            }
            Spacer(minLength: Spacing.s)
        }
        .frame(minHeight: 44)
        .accessibilityElement(children: .combine)
    }
}
