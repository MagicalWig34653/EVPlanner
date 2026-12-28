import SwiftUI

/// Domain-neutral visual vocabulary for station categories. Feature modules
/// map their category model to this style at the UI boundary.
public enum EVMapMarkerStyle: Sendable, CaseIterable {
    case standard, preferredProvider, plannedStop, restrictedAccess, lowDataQuality, unknownStatus

    public var color: Color {
        switch self {
        case .standard: SemanticColor.markerStandard
        case .preferredProvider: SemanticColor.markerPreferredProvider
        case .plannedStop: SemanticColor.markerPlannedStop
        case .restrictedAccess: SemanticColor.markerRestrictedAccess
        case .lowDataQuality: SemanticColor.markerLowDataQuality
        case .unknownStatus: SemanticColor.markerUnknownStatus
        }
    }

    public var symbol: String {
        switch self {
        case .standard: "bolt.fill"
        case .preferredProvider: "star.fill"
        case .plannedStop: "checkmark"
        case .restrictedAccess: "lock.fill"
        case .lowDataQuality: "exclamationmark"
        case .unknownStatus: "questionmark"
        }
    }

    public var shape: AnyShape {
        switch self {
        case .standard, .preferredProvider: AnyShape(Circle())
        case .plannedStop: AnyShape(RoundedRectangle(cornerRadius: Radius.s, style: .continuous))
        case .restrictedAccess: AnyShape(Capsule())
        case .lowDataQuality: AnyShape(EVMarkerDiamond())
        case .unknownStatus: AnyShape(RoundedRectangle(cornerRadius: Radius.xs))
        }
    }
}

public struct EVMapMarkerPill: View {
    private let title: String
    private let subtitle: String?
    private let style: EVMapMarkerStyle
    private let categoryLabel: String
    private let onSelect: () -> Void

    public init(title: String, subtitle: String? = nil, style: EVMapMarkerStyle, categoryLabel: String, onSelect: @escaping () -> Void) {
        self.title = title
        self.subtitle = subtitle
        self.style = style
        self.categoryLabel = categoryLabel
        self.onSelect = onSelect
    }

    public var body: some View {
        Button(action: onSelect) {
            HStack(spacing: Spacing.s) {
                Image(systemName: style.symbol)
                    .font(.caption.bold())
                    .foregroundStyle(.white)
                    .frame(width: 30, height: 30)
                    .background(style.color, in: style.shape)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 0) {
                    Text(title).font(Typography.caption.weight(.semibold))
                    if let subtitle { Text(subtitle).font(Typography.caption).foregroundStyle(SemanticColor.secondaryText) }
                }
                .fixedSize(horizontal: true, vertical: true)
            }
            .padding(.horizontal, Spacing.s)
            .padding(.vertical, Spacing.xs)
            .background(.regularMaterial, in: Capsule())
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(subtitle.map { "\(title), \($0)" } ?? title)
        .accessibilityValue(categoryLabel)
        .accessibilityHint(String(localized: "mapMarker.select.hint", bundle: .module))
        .accessibilityIdentifier(EVAccessibilityID.ChargingStation.mapMarker.rawValue)
    }
}

private struct EVMarkerDiamond: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.midX, y: rect.minY)); path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY)); path.addLine(to: CGPoint(x: rect.minX, y: rect.midY)); path.closeSubpath()
        }
    }
}

#Preview("EVMapMarkerPill — Light") {
    VStack { EVMapMarkerPill(title: "Example Energy", subtitle: "€0.55/kWh", style: .standard, categoryLabel: "Available") {}
        EVMapMarkerPill(title: "Example Energy", subtitle: "Price unavailable", style: .lowDataQuality, categoryLabel: "Low data quality") {} }
    .padding().environment(\.colorScheme, .light)
}

#Preview("EVMapMarkerPill — Dark") {
    VStack { EVMapMarkerPill(title: "Example Energy", subtitle: "€0.55/kWh", style: .standard, categoryLabel: "Available") {}
        EVMapMarkerPill(title: "Example Energy", subtitle: "Price unavailable", style: .lowDataQuality, categoryLabel: "Low data quality") {} }
    .padding().environment(\.colorScheme, .dark)
}
