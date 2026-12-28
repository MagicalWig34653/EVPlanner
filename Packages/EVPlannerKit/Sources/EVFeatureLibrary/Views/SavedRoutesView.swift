import SwiftUI
import EVDomain
import EVDesignSystem

public struct SavedRoutesView: View {
    @Bindable private var model: SavedRoutesModel
    private let onOpen: (TripPlan) -> Void

    public init(model: SavedRoutesModel, onOpen: @escaping (TripPlan) -> Void) {
        self.model = model
        self.onOpen = onOpen
    }

    public var body: some View {
        Group {
            switch model.state {
            case .idle, .loading:
                EVLoadingStateView(stageLabel: String(localized: "library.loading", bundle: .module))
            case let .failed(message):
                EVErrorStateView(message: message, retryTitle: String(localized: "library.retry", bundle: .module)) { Task { await model.load() } }
            case .loaded where model.plans.isEmpty:
                EVEmptyStateView(title: String(localized: "library.empty.title", bundle: .module), message: String(localized: "library.empty.message", bundle: .module), systemImage: "bookmark")
                    .accessibilityIdentifier(EVAccessibilityID.Library.emptyState.rawValue)
            case .loaded:
                List {
                    ForEach(model.summaries) { summary in
                        let plan = summary.plan
                        let startAction: (() -> Void)? = (model.canStartNavigation && plan.status == .planned)
                            ? { Task { await model.start(id: plan.id) } }
                            : nil
                        // `nil` for an `.active` plan: deleting the
                        // `TripPlan` backing a currently-running trip
                        // breaks `ResumeActiveTripUseCase`'s ability to
                        // find it after a relaunch (review finding: "a
                        // saved route can delete the plan backing a
                        // just-started active trip").
                        let deleteAction: (() -> Void)? = (plan.status == .active)
                            ? nil
                            : { Task { await model.delete(id: plan.id) } }
                        SavedRouteRow(
                            plan: plan,
                            stopCount: summary.stopCount,
                            travelTime: summary.travelTime,
                            onOpen: { onOpen(plan) },
                            onStart: startAction,
                            onDelete: deleteAction
                        )
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier(EVAccessibilityID.Library.list.rawValue)
            }
        }
        .navigationTitle(String(localized: "library.title", bundle: .module))
        // Every appearance: ending a trip changes plans behind this list.
        .task { await model.load() }
        .alert(String(localized: "library.tripRunning.title", bundle: .module), isPresented: $model.showsTripRunningNotice) {
            Button(String(localized: "library.tripRunning.dismiss", bundle: .module), role: .cancel) {}
        } message: {
            Text(String(localized: "library.tripRunning.message", bundle: .module))
        }
        .refreshable { await model.load() }
    }
}

#Preview("SavedRoutesView — Loaded, Light and Dark") {
    Group {
        NavigationStack { SavedRoutesView(model: SavedRoutesFixtures.savedRoutesModel(), onOpen: { _ in }) }
            .environment(\.colorScheme, .light)
        NavigationStack { SavedRoutesView(model: SavedRoutesFixtures.savedRoutesModel(), onOpen: { _ in }) }
            .environment(\.colorScheme, .dark)
    }
}

#Preview("SavedRoutesView — Empty") {
    NavigationStack { SavedRoutesView(model: SavedRoutesFixtures.emptySavedRoutesModel(), onOpen: { _ in }) }
}
