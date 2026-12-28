import SwiftUI
import EVDomain
import EVDesignSystem
import struct EVDesignSystem.EnergyFormatter

public struct ItinerarySegmentRow: View {
    private let row: RouteEnergyPreviewRow
    private let isSelected: Bool
    private let isPlanning: Bool
    private let onSelect: () -> Void
    private let distanceFormatter = DistanceFormatter()
    private let durationFormatter = DurationFormatter()
    private let energyFormatter = EnergyFormatter()

    public init(row: RouteEnergyPreviewRow, isSelected: Bool, isPlanning: Bool = false, onSelect: @escaping () -> Void) {
        self.row = row
        self.isSelected = isSelected
        self.isPlanning = isPlanning
        self.onSelect = onSelect
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline) {
                    routeTitle
                    Spacer()
                    reachabilityBadge
                }
                VStack(alignment: .leading, spacing: Spacing.s) {
                    routeTitle
                    reachabilityBadge
                }
            }

            ViewThatFits(in: .horizontal) {
                HStack(spacing: Spacing.s) { statTiles }
                VStack(spacing: Spacing.s) { statTiles }
            }

            if isPlanning {
                HStack(spacing: Spacing.s) {
                    ProgressView()
                    Text(String(localized: "route.planning", bundle: .module))
                        .font(Typography.caption)
                        .foregroundStyle(SemanticColor.secondaryText)
                }
            }
        }
        .padding(Spacing.m)
        .background(SemanticColor.secondarySurface, in: RoundedRectangle(cornerRadius: Radius.m))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.m)
                .stroke(isSelected ? SemanticColor.accent : .clear, lineWidth: 2)
        }
        .contentShape(.rect)
        .onTapGesture(perform: onSelect)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(routeSelectionLabel)
        .accessibilityValue(routeSummaryAccessibilityValue)
        .accessibilityHint(String(localized: "route.select.hint", bundle: .module))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(
            named: String(localized: "route.select.action", bundle: .module),
            onSelect
        )
        .accessibilityIdentifier(EVAccessibilityID.Planning.itineraryRow.rawValue)
    }

    private var routeTitle: some View {
        Text(routeSelectionLabel)
            .font(Typography.headline)
    }

    @ViewBuilder
    private var statTiles: some View {
        EVStatTile(label: String(localized: "Distance", bundle: .module), value: distance, systemImage: "road.lanes")
        EVStatTile(label: String(localized: "Travel time", bundle: .module), value: travelTime, systemImage: "clock")
        EVStatTile(label: String(localized: "Energy", bundle: .module), value: energy, systemImage: "bolt.fill")
    }

    @ViewBuilder
    private var reachabilityBadge: some View {
        switch row.envelope.outcome {
        case .allSegmentsReachable:
            EVConfidenceBadge(
                String(localized: "Route reachable", bundle: .module),
                tone: .positive,
                systemImage: "checkmark.circle.fill"
            )
                .accessibilityIdentifier(EVAccessibilityID.Planning.reachabilityBadge.rawValue)
        case .stopRequired:
            EVConfidenceBadge(
                String(localized: "Charging stop needed", bundle: .module),
                tone: .informational,
                systemImage: "bolt.circle.fill",
                accessibilityHint: String(localized: "reachability.stopNeeded.hint", bundle: .module)
            )
            .accessibilityIdentifier(EVAccessibilityID.Planning.reachabilityBadge.rawValue)
        case .alreadyAtOrBelowReserve:
            EVConfidenceBadge(
                String(localized: "Charge too low", bundle: .module),
                tone: .critical,
                systemImage: "exclamationmark.triangle.fill",
                accessibilityHint: String(localized: "reachability.chargeLow.hint", bundle: .module)
            )
            .tint(SemanticColor.reachabilityRisk)
            .accessibilityIdentifier(EVAccessibilityID.Planning.reachabilityBadge.rawValue)
        }
    }

    private var distance: String { distanceFormatter.string(from: row.totalDistance) }
    private var travelTime: String { durationFormatter.string(from: row.candidate.expectedTravelTime) }
    private var energy: String { energyFormatter.string(from: row.totalEnergyConsumed) }

    private var routeSummaryAccessibilityValue: String {
        let listSeparator = String(localized: "route.summary.listSeparator", bundle: .module)
        let sentenceSeparator = String(localized: "route.summary.sentenceSeparator", bundle: .module)
        return distance + listSeparator + travelTime + listSeparator + energy
            + sentenceSeparator + reachabilityText
    }

    private var routeSelectionLabel: String {
        isSelected
            ? String(localized: "Selected route", bundle: .module)
            : String(localized: "Alternative route", bundle: .module)
    }

    private var reachabilityText: String {
        switch row.envelope.outcome {
        case .allSegmentsReachable:
            String(localized: "reachability.reachable.value", bundle: .module)
        case .stopRequired:
            String(localized: "reachability.stopNeeded.value", bundle: .module)
        case .alreadyAtOrBelowReserve:
            String(localized: "reachability.chargeLow.value", bundle: .module)
        }
    }
}
