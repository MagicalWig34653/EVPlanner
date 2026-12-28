import SwiftUI
import EVDomain
import EVDesignSystem

public struct ChargingStopPlanRow: View {
    private let stop: ChargingStopPlan
    private let stateOfChargeFormatter = StateOfChargeFormatter()
    private let durationFormatter = DurationFormatter()
    private let moneyFormatter = MoneyFormatter()

    public init(stop: ChargingStopPlan) {
        self.stop = stop
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            Text(stop.station.operatorIdentity.displayName)
                .font(Typography.headline)
                .foregroundStyle(SemanticColor.primaryText)

            ViewThatFits(in: .horizontal) {
                HStack(spacing: Spacing.s) { stopStats }
                VStack(spacing: Spacing.s) { stopStats }
            }

            if !stop.alternatives.isEmpty {
                DisclosureGroup(String(localized: "routeComparison.alternatives.title", bundle: .module)) {
                    VStack(alignment: .leading, spacing: Spacing.s) {
                        ForEach(stop.alternatives, id: \.station.id) { alternative in
                            Text(alternative.station.operatorIdentity.displayName)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .padding(.top, Spacing.s)
                }
                .accessibilityIdentifier(EVAccessibilityID.RouteComparison.alternatives.rawValue)
            }
        }
        .padding(Spacing.m)
        .background(SemanticColor.secondarySurface, in: RoundedRectangle(cornerRadius: Radius.m))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(EVAccessibilityID.RouteComparison.stopRow.rawValue)
    }

    @ViewBuilder
    private var stopStats: some View {
        EVStatTile(
            label: String(localized: "routeComparison.stop.arrivalSoC", bundle: .module),
            value: stateOfChargeFormatter.string(from: stop.arrivalSoC),
            systemImage: "battery.25percent"
        )
        EVStatTile(
            label: String(localized: "routeComparison.stop.departureSoC", bundle: .module),
            value: stateOfChargeFormatter.string(from: stop.departureSoC),
            systemImage: "battery.75percent"
        )
        EVStatTile(
            label: String(localized: "routeComparison.stop.duration", bundle: .module),
            value: durationFormatter.string(from: stop.estimatedDuration),
            systemImage: "clock"
        )
        EVStatTile(
            label: String(localized: "routeComparison.stop.price", bundle: .module),
            value: priceValue,
            systemImage: "eurosign.circle"
        )
    }

    /// `EffectivePrice` has three real states (ADR-0012) — a confident point
    /// value, an honest range, or genuinely unresolved — and this row must
    /// represent all three distinctly rather than defaulting an unresolved
    /// price to something that reads as a real number.
    private var priceValue: String {
        if let amount = stop.effectivePrice.amount {
            return moneyFormatter.string(from: amount)
        }
        if let range = stop.effectivePrice.range {
            return moneyFormatter.string(from: range)
        }
        return String(localized: "routeComparison.stop.priceUnavailable", bundle: .module)
    }
}
