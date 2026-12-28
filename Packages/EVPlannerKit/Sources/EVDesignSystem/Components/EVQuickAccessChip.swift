import SwiftUI

public struct EVQuickAccessChip: View {
    private let title: String
    private let subtitle: String?
    private let systemImage: String
    private let action: (() -> Void)?

    public init(title: String, subtitle: String? = nil, systemImage: String, action: (() -> Void)? = nil) {
        self.title = title; self.subtitle = subtitle; self.systemImage = systemImage; self.action = action
    }

    public var body: some View {
        Group {
            if let action { Button(action: action) { content }.buttonStyle(.plain) } else { content.opacity(0.65) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(title)
        .accessibilityValue(subtitle ?? String(localized: "quickAccess.notSetUp", bundle: .module))
        .accessibilityHint(action == nil ? String(localized: "quickAccess.unavailable.hint", bundle: .module) : String(localized: "quickAccess.open.hint", bundle: .module))
        .accessibilityIdentifier(EVAccessibilityID.Shell.quickAccessChip.rawValue)
    }

    private var content: some View {
        HStack(spacing: Spacing.s) {
            Image(systemName: systemImage).font(.title3).foregroundStyle(SemanticColor.accent).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(title).font(Typography.callout.weight(.medium)).fixedSize(horizontal: false, vertical: true)
                if let subtitle { Text(subtitle).font(Typography.caption).foregroundStyle(SemanticColor.secondaryText).fixedSize(horizontal: false, vertical: true) }
            }
        }
        .padding(.horizontal, Spacing.s).padding(.vertical, Spacing.s)
        .frame(minWidth: 108, minHeight: 44, alignment: .leading)
        .background(SemanticColor.secondarySurface, in: RoundedRectangle(cornerRadius: Radius.l, style: .continuous))
    }
}

#Preview("EVQuickAccessChip — Light") {
    HStack { EVQuickAccessChip(title: "Home", subtitle: "12 min", systemImage: "house.fill", action: {})
        EVQuickAccessChip(title: "Work", systemImage: "briefcase.fill") }
    .padding().environment(\.colorScheme, .light)
}

#Preview("EVQuickAccessChip — Dark") {
    HStack { EVQuickAccessChip(title: "Home", subtitle: "12 min", systemImage: "house.fill", action: {})
        EVQuickAccessChip(title: "Work", systemImage: "briefcase.fill") }
    .padding().environment(\.colorScheme, .dark)
}
