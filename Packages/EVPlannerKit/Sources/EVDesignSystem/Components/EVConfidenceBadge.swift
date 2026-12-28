import SwiftUI

public enum EVConfidenceTone: Sendable {
    case positive
    case informational
    case caution
    case critical
    case neutral

    fileprivate var color: Color {
        switch self {
        case .positive: .green
        case .informational: .blue
        case .caution: .orange
        case .critical: .red
        case .neutral: .secondary
        }
    }
}

public struct EVConfidenceBadge: View {
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    private let label: String
    private let tone: EVConfidenceTone
    private let systemImage: String
    private let accessibilityHint: String?

    public init(
        _ label: String,
        tone: EVConfidenceTone,
        systemImage: String,
        accessibilityHint: String? = nil
    ) {
        self.label = label
        self.tone = tone
        self.systemImage = systemImage
        self.accessibilityHint = accessibilityHint
    }

    public var body: some View {
        Label(label, systemImage: systemImage)
            .font(.caption.weight(.semibold))
            .foregroundStyle(tone.color)
            .padding(.horizontal, Spacing.s)
            .padding(.vertical, Spacing.xs)
            .background(tone.color.opacity(colorSchemeContrast == .increased ? 0.2 : 0.12))
            .clipShape(.capsule)
            .overlay {
                Capsule()
                    .stroke(tone.color, lineWidth: colorSchemeContrast == .increased ? 2 : 1)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(String(localized: "accessibility.confidence", bundle: .module))
            .accessibilityValue(label)
            .accessibilityHint(accessibilityHint ?? "")
    }
}

#Preview("EVConfidenceBadge — Light and Dark") {
    VStack(alignment: .leading) {
        EVConfidenceBadge(String(localized: "Verified", bundle: .module), tone: .positive, systemImage: "checkmark.seal.fill")
            .environment(\.colorScheme, .light)
        EVConfidenceBadge(String(localized: "Uncertain", bundle: .module), tone: .caution, systemImage: "questionmark.diamond.fill")
            .environment(\.colorScheme, .dark)
    }
    .padding()
}
