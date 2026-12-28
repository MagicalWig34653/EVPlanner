import SwiftUI
import EVApplication
import EVDomain
import EVDesignSystem

public struct ChargingStationMarker: View {
    private let station: DisclosedChargingStation
    private let category: StationCategory
    private let isDot: Bool
    private let onSelect: () -> Void

    public init(station: DisclosedChargingStation, category: StationCategory, isDot: Bool = false, onSelect: @escaping () -> Void) {
        self.station = station
        self.category = category
        self.isDot = isDot
        self.onSelect = onSelect
    }

    public var body: some View {
        Button(action: onSelect) {
            // The symbol stays visible even at dot size - `.standard` and
            // `.preferredProvider` share the same circular shape, so
            // suppressing the symbol entirely would leave them distinguishable
            // by color alone (review finding; this codebase's own rule:
            // category is never color-only).
            Image(systemName: category.symbol)
                .font(isDot ? .system(size: 8, weight: .bold) : .caption.bold())
                .foregroundStyle(.white)
                .frame(width: isDot ? 14 : 34, height: isDot ? 14 : 34)
                .background(category.color, in: category.shape)
                .overlay { category.shape.stroke(.white, lineWidth: 2) }
                .shadow(radius: 2, y: 1)
                // The 34×34 visual size matches map-pin conventions, but the
                // tappable region must still meet the 44×44 minimum touch
                // target (review finding) - a transparent frame enlarges the
                // hit area without enlarging the marker itself.
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(station.station.operatorIdentity.displayName)
        .accessibilityValue(category.accessibilityName)
        .accessibilityHint(String(localized: "map.station.hint", bundle: .module))
        .accessibilityIdentifier(EVAccessibilityID.ChargingStation.row.rawValue)
    }
}

private struct Diamond: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.midY))
        path.closeSubpath()
        return path
    }
}

extension StationCategory {
    var markerStyle: EVMapMarkerStyle {
        switch self {
        case .standard: .standard
        case .preferredProvider: .preferredProvider
        case .plannedStop: .plannedStop
        case .restrictedAccess: .restrictedAccess
        case .lowDataQuality: .lowDataQuality
        case .unknownStatus: .unknownStatus
        }
    }
    var color: Color { markerStyle.color }
    var symbol: String { markerStyle.symbol }
    var shape: AnyShape { markerStyle.shape }
    var accessibilityName: String {
        String(localized: String.LocalizationValue("map.station.category.\(localizationName)"), bundle: .module)
    }
    private var localizationName: String {
        switch self {
        case .standard: "standard"; case .preferredProvider: "preferredProvider"; case .plannedStop: "plannedStop"
        case .restrictedAccess: "restrictedAccess"; case .lowDataQuality: "lowDataQuality"; case .unknownStatus: "unknownStatus"
        }
    }
}

#Preview("ChargingStationMarker — All categories, Light") {
    HStack(spacing: Spacing.m) {
        ForEach(StationCategory.allCases, id: \.self) { category in
            ChargingStationMarker(station: try! PlanningFixtures.disclosedStation(), category: category) {}
        }
    }
    .padding(Spacing.m)
    .environment(\.colorScheme, .light)
}

#Preview("ChargingStationMarker — All categories, Dark") {
    HStack(spacing: Spacing.m) {
        ForEach(StationCategory.allCases, id: \.self) { category in
            ChargingStationMarker(station: try! PlanningFixtures.disclosedStation(), category: category) {}
        }
    }
    .padding(Spacing.m)
    .environment(\.colorScheme, .dark)
}
