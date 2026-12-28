import SwiftUI
import EVApplication
import EVCore
import EVDomain
import EVDesignSystem

public struct RouteSummarySheetView: View {
    private let request: RouteRequest
    private let result: PlanTripUseCase.ProfileResult
    private let arrivalStateOfCharge: StateOfCharge?
    private let vehicleName: String?
    private let onGo: () -> Void
    private let onSave: () -> Void
    private let onEdit: () -> Void
    private let onShare: (() -> Void)?
    private let durationFormatter = DurationFormatter()
    private let distanceFormatter = DistanceFormatter()
    private let socFormatter = StateOfChargeFormatter()
    private let moneyFormatter = MoneyFormatter()

    public init(
        request: RouteRequest,
        result: PlanTripUseCase.ProfileResult,
        arrivalStateOfCharge: StateOfCharge?,
        vehicleName: String? = nil,
        onGo: @escaping () -> Void,
        onSave: @escaping () -> Void,
        onEdit: @escaping () -> Void,
        // `nil` hides the control entirely rather than showing a button that
        // produces no response - no sharing capability exists yet (review
        // finding: "the visible Share action is enabled but wired to an
        // empty closure").
        onShare: (() -> Void)? = nil
    ) {
        self.request = request; self.result = result; self.arrivalStateOfCharge = arrivalStateOfCharge; self.vehicleName = vehicleName
        self.onGo = onGo; self.onSave = onSave; self.onEdit = onEdit; self.onShare = onShare
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.l) {
                VStack(spacing: Spacing.s) {
                    EVSummaryRow(label: String(localized: "summary.start", bundle: .module), value: request.origin.name ?? String(localized: "value.unavailable", bundle: .module), systemImage: "circle")
                    EVSummaryRow(label: String(localized: "summary.destination", bundle: .module), value: request.destination.name ?? String(localized: "value.unavailable", bundle: .module), systemImage: "flag.checkered")
                }
                EVMetricStrip(metrics: metrics)
                VStack(spacing: Spacing.s) {
                    if let vehicleName {
                        EVSummaryRow(label: String(localized: "summary.vehicle", bundle: .module), value: vehicleName, systemImage: "car.fill")
                    }
                    EVSummaryRow(label: String(localized: "summary.stops", bundle: .module), value: result.optimizerResult.plan.count.formatted(), systemImage: "bolt.car")
                    EVSummaryRow(label: String(localized: "summary.arrivalSoC", bundle: .module), value: arrivalStateOfCharge.map { socFormatter.string(from: $0) } ?? String(localized: "value.unavailable", bundle: .module), systemImage: "battery.25percent")
                    EVSummaryRow(label: String(localized: "summary.cost", bundle: .module), value: cost, systemImage: "creditcard")
                }

                if result.optimizerResult.infeasible {
                    // The optimizer explicitly could not find a feasible
                    // sequence of stops - the deleted `RouteComparisonView`
                    // treated this as a hard error, not a route to offer
                    // "Go" on (review finding: "infeasible optimizer results
                    // can still be persisted and started").
                    EVErrorStateView(
                        title: String(localized: "summary.infeasible.title", bundle: .module),
                        message: String(localized: "summary.infeasible.message", bundle: .module),
                        retryTitle: String(localized: "summary.edit", bundle: .module),
                        retryAction: onEdit
                    )
                } else {
                    EVProminentActionButton(String(localized: "summary.go", bundle: .module), systemImage: "location.fill", action: onGo)
                        .accessibilityHint(String(localized: "summary.go.hint", bundle: .module))
                        .accessibilityIdentifier(EVAccessibilityID.Shell.goButton.rawValue)
                }

                ViewThatFits {
                    HStack { secondaryButtons }
                    VStack { secondaryButtons }
                }
            }.padding(Spacing.m)
        }
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder private var secondaryButtons: some View {
        secondaryButton("summary.save", "bookmark", onSave)
        secondaryButton("summary.edit", "slider.horizontal.3", onEdit)
        if let onShare {
            secondaryButton("summary.share", "square.and.arrow.up", onShare)
        }
    }

    private var metrics: [EVMetric] {
        let distance = result.route.segments.reduce(Distance.zero) { $0 + $1.distance }
        let chargeTime = result.optimizerResult.plan.reduce(Duration.zero) { $0 + $1.estimatedDuration }
        let totalTime = result.route.expectedTravelTime + chargeTime
        return [
            EVMetric(id: "time", label: String(localized: "summary.travelTime", bundle: .module), value: durationFormatter.string(from: totalTime), systemImage: "clock"),
            EVMetric(id: "distance", label: String(localized: "summary.distance", bundle: .module), value: distanceFormatter.string(from: distance), systemImage: "road.lanes"),
            EVMetric(id: "eta", label: String(localized: "summary.eta", bundle: .module), value: request.departureDate.addingTimeInterval(totalTime.seconds).formatted(date: .omitted, time: .shortened), systemImage: "flag.checkered")
        ]
    }
    /// Mirrors the deleted `RouteComparisonView.totalCostText(for:)`: a
    /// point total or range that excluded a differently-denominated stop
    /// must say so, never present as a complete estimate (review finding:
    /// "currency-conflicted costs are presented as complete estimates").
    private var cost: String {
        if let total = result.tripCost.total {
            let key: String.LocalizationValue = result.tripCost.currencyConflict ? "routeComparison.totalCost.partial" : "routeComparison.totalCost.total"
            return String(localized: key, bundle: .module) + " " + moneyFormatter.string(from: total)
        }
        if let range = result.tripCost.range {
            let key: String.LocalizationValue = result.tripCost.currencyConflict ? "routeComparison.totalCost.rangePartial" : "routeComparison.totalCost.range"
            return String(localized: key, bundle: .module) + " " + moneyFormatter.string(from: range)
        }
        return String(localized: "value.unavailable", bundle: .module)
    }
    private func secondaryButton(_ key: String.LocalizationValue, _ image: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Label(String(localized: key, bundle: .module), systemImage: image).frame(maxWidth: .infinity, minHeight: 44) }.buttonStyle(.glass)
    }
}

#Preview("RouteSummarySheetView — Light and Dark") {
    Group {
        RouteSummarySheetView(
            request: PlanningFixtures.routeRequest,
            result: PlanningFixtures.profileResult,
            arrivalStateOfCharge: StateOfCharge(percentage: 42),
            onGo: {}, onSave: {}, onEdit: {}, onShare: {}
        )
        .environment(\.colorScheme, .light)

        RouteSummarySheetView(
            request: PlanningFixtures.routeRequest,
            result: PlanningFixtures.profileResult,
            arrivalStateOfCharge: StateOfCharge(percentage: 42),
            onGo: {}, onSave: {}, onEdit: {}, onShare: {}
        )
        .environment(\.colorScheme, .dark)
    }
}

#Preview("RouteSummarySheetView — Accessibility XL") {
    RouteSummarySheetView(
        request: PlanningFixtures.routeRequest,
        result: PlanningFixtures.profileResult,
        arrivalStateOfCharge: StateOfCharge(percentage: 42),
        onGo: {}, onSave: {}, onEdit: {}, onShare: {}
    )
    .dynamicTypeSize(.accessibility3)
}
