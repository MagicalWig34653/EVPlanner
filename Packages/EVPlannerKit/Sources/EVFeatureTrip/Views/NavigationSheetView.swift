import SwiftUI
import EVCore
import EVDomain
import EVDesignSystem

public struct NavigationSheetView: View {
    @Bindable private var model: ActiveTripModel
    private let remainingRange: Distance?
    private let nextChargeStopName: String?
    private let expectedArrivalStateOfCharge: StateOfCharge?
    private let durationFormatter = DurationFormatter()
    private let distanceFormatter = DistanceFormatter()
    private let socFormatter = StateOfChargeFormatter()

    public init(model: ActiveTripModel, remainingRange: Distance? = nil, nextChargeStopName: String? = nil, expectedArrivalStateOfCharge: StateOfCharge? = nil) {
        self.model = model; self.remainingRange = remainingRange; self.nextChargeStopName = nextChargeStopName; self.expectedArrivalStateOfCharge = expectedArrivalStateOfCharge
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.l) {
                switch model.state {
                case .noActiveTrip:
                    EVEmptyStateView(title: String(localized: "activeTrip.empty.title", bundle: .module), message: String(localized: "activeTrip.empty.message", bundle: .module), systemImage: "car")
                case let .failed(message):
                    EVErrorStateView(
                        message: message,
                        retryTitle: model.isTripRunning
                            ? String(localized: "activeTrip.failure.backToTrip", bundle: .module)
                            : String(localized: "activeTrip.failure.dismiss", bundle: .module),
                        retryAction: { model.clearFailure() }
                    )
                case let .active(trip, progress): activeContent(trip, progress)
                }
            }.padding(Spacing.m)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(EVAccessibilityID.Navigation.sheetContainer.rawValue)
    }

    @ViewBuilder private func activeContent(_ trip: ActiveTrip, _ progress: NavigationProgress?) -> some View {
        ActiveTripStateBadge(state: trip.state)
        if let progress {
            EVMetricStrip(metrics: metrics(progress)).accessibilityIdentifier(EVAccessibilityID.ActiveTrip.progressContainer.rawValue)
            EVSummaryRow(label: String(localized: "navigation.nextStop", bundle: .module), value: nextChargeStopName ?? String(localized: "navigation.unavailable", bundle: .module), systemImage: "bolt.car.fill")
                .accessibilityIdentifier(EVAccessibilityID.Navigation.nextStopSummary.rawValue)
            EVSummaryRow(label: String(localized: "navigation.arrivalSoC", bundle: .module), value: expectedArrivalStateOfCharge.map { socFormatter.string(from: $0) } ?? String(localized: "navigation.unavailable", bundle: .module), systemImage: "battery.25percent")
                .accessibilityIdentifier(EVAccessibilityID.Navigation.arrivalSoC.rawValue)
        } else {
            Text(String(localized: "activeTrip.progress.unavailable", bundle: .module)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        if trip.isFinished {
            // `ActiveTripActionBar` deliberately shows no controls once a
            // trip is terminal - without this, nothing could ever return the
            // shell to planning (review finding: "arrived or abandoned trips
            // permanently monopolize the shell").
            EVProminentActionButton(String(localized: "navigation.done", bundle: .module), systemImage: "checkmark.circle.fill") {
                Task { await model.dismissCompletedTrip() }
            }
        } else {
            ActiveTripActionBar(
                state: trip.state, canReplan: progress != nil,
                pause: { Task { await model.pause() } }, resume: { Task { await model.resumeFromPause() } }, abandon: { Task { await model.abandon() } },
                replan: { guard let progress else { return }; Task { await model.replanFromCurrentLocation(coordinate: progress.currentCoordinate, currentSoC: progress.currentStateOfCharge) } }
            )
        }
    }

    private func metrics(_ progress: NavigationProgress) -> [EVMetric] {
        [
            EVMetric(id: "remainingTime", label: String(localized: "navigation.remainingTime", bundle: .module), value: durationFormatter.string(from: progress.estimatedTimeRemaining), systemImage: "clock"),
            EVMetric(id: "eta", label: String(localized: "navigation.eta", bundle: .module), value: progress.updatedAt.addingTimeInterval(progress.estimatedTimeRemaining.seconds).formatted(date: .omitted, time: .shortened), systemImage: "flag.checkered"),
            EVMetric(id: "range", label: String(localized: "navigation.remainingRange", bundle: .module), value: remainingRange.map { distanceFormatter.string(from: $0) } ?? String(localized: "navigation.unavailable", bundle: .module), systemImage: "road.lanes")
        ]
    }
}

#Preview("NavigationSheetView — Driving, Light and Dark") {
    Group {
        NavigationSheetView(
            model: TripFixtures.activeTripModel(previewState: .active(TripFixtures.trip, TripFixtures.progress)),
            remainingRange: .kilometers(140),
            nextChargeStopName: "Voltpark Musterfeld",
            expectedArrivalStateOfCharge: StateOfCharge(percentage: 18)
        )
        .environment(\.colorScheme, .light)

        NavigationSheetView(model: TripFixtures.activeTripModel(previewState: .noActiveTrip))
            .environment(\.colorScheme, .dark)
    }
}
