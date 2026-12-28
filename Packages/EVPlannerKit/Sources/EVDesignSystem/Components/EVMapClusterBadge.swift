import SwiftUI

public struct EVMapClusterBadge: View {
    private let count: Int
    private let style: EVMapMarkerStyle
    private let categoryLabel: String
    private let onSelect: () -> Void

    public init(count: Int, style: EVMapMarkerStyle, categoryLabel: String, onSelect: @escaping () -> Void) {
        self.count = count; self.style = style; self.categoryLabel = categoryLabel; self.onSelect = onSelect
    }

    public var body: some View {
        Button(action: onSelect) {
            ZStack {
                Circle().fill(style.color)
                Image(systemName: style.symbol).font(.caption2).foregroundStyle(.white.opacity(0.8)).offset(y: -9)
                Text(count.formatted()).font(Typography.caption.weight(.bold)).foregroundStyle(.white).offset(y: 5)
            }
            .frame(width: 44, height: 44).overlay(Circle().stroke(.white, lineWidth: 2)).shadow(radius: 2, y: 1)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(format: String(localized: "mapCluster.count.format", bundle: .module), locale: .autoupdatingCurrent, count))
        .accessibilityValue(categoryLabel)
        .accessibilityHint(String(localized: "mapCluster.zoom.hint", bundle: .module))
        .accessibilityIdentifier(EVAccessibilityID.ChargingStation.mapCluster.rawValue)
    }
}

#Preview("EVMapClusterBadge — Light") {
    HStack { EVMapClusterBadge(count: 12, style: .preferredProvider, categoryLabel: "Preferred") {}
        EVMapClusterBadge(count: 38, style: .restrictedAccess, categoryLabel: "Restricted") {} }
    .padding().environment(\.colorScheme, .light)
}

#Preview("EVMapClusterBadge — Dark") {
    HStack { EVMapClusterBadge(count: 12, style: .preferredProvider, categoryLabel: "Preferred") {}
        EVMapClusterBadge(count: 38, style: .restrictedAccess, categoryLabel: "Restricted") {} }
    .padding().environment(\.colorScheme, .dark)
}
