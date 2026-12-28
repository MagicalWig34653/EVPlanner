import SwiftUI
import EVDomain
import EVDesignSystem

public struct SearchResultsSheetView: View {
    public enum Target: Sendable, Equatable { case origin, destination }
    @Bindable private var model: PlanningCanvasModel
    private let target: Target
    private let onSelect: (PlaceSuggestion) -> Void

    public init(model: PlanningCanvasModel, target: Target, onSelect: @escaping (PlaceSuggestion) -> Void) {
        self.model = model
        self.target = target
        self.onSelect = onSelect
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            EVSearchField(text: query, prompt: prompt, onSubmit: search)
                .accessibilityLabel(prompt)
                .accessibilityIdentifier(fieldID)
            stateContent
        }
        .padding(Spacing.m)
    }

    @ViewBuilder private var stateContent: some View {
        switch searchState {
        case .searching:
            EVLoadingStateView(stageLabel: String(localized: "search.loading", bundle: .module))
        case let .failed(failure):
            EVErrorStateView(message: failure.message, retryAction: search)
        case .idle where results.isEmpty:
            EVEmptyStateView(title: String(localized: "search.empty.title", bundle: .module), message: String(localized: "search.empty.message", bundle: .module), systemImage: "magnifyingglass")
        case .idle:
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(results) { suggestion in
                        Button {
                            select(suggestion)
                        } label: {
                            HStack(spacing: Spacing.m) {
                                Image(systemName: "mappin.circle.fill").foregroundStyle(SemanticColor.accent).accessibilityHidden(true)
                                VStack(alignment: .leading, spacing: Spacing.xs) {
                                    Text(suggestion.name).font(Typography.body).foregroundStyle(SemanticColor.primaryText)
                                    if let subtitle = suggestion.subtitle { Text(subtitle).font(Typography.caption).foregroundStyle(SemanticColor.secondaryText) }
                                }
                                Spacer()
                            }
                            .frame(minHeight: 44).contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(suggestion.name)
                        .accessibilityValue(suggestion.subtitle ?? "")
                        .accessibilityHint(String(localized: "search.result.hint", bundle: .module))
                        .accessibilityIdentifier(rowID)
                        Divider()
                    }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier(listID)
        }
    }

    private var query: Binding<String> { target == .origin ? $model.originQuery : $model.destinationQuery }
    private var prompt: String { String(localized: target == .origin ? "search.origin.prompt" : "search.destination.prompt", bundle: .module) }
    private var results: [PlaceSuggestion] { target == .origin ? model.originResults : model.destinationResults }
    private var searchState: PlanningCanvasModel.SearchState { target == .origin ? model.originSearchState : model.destinationSearchState }
    private var fieldID: String { (target == .origin ? EVAccessibilityID.Planning.originSearchField : .destinationSearchField).rawValue }
    private var listID: String { (target == .origin ? EVAccessibilityID.Planning.originSearchResultsList : .searchResultsList).rawValue }
    private var rowID: String { (target == .origin ? EVAccessibilityID.Planning.originSearchResultRow : .searchResultRow).rawValue }
    private func search() { target == .origin ? model.searchOrigin() : model.searchDestination() }
    private func select(_ suggestion: PlaceSuggestion) {
        if target == .origin { model.selectedOrigin = suggestion; model.originQuery = suggestion.name }
        else { model.selectedDestination = suggestion; model.destinationQuery = suggestion.name }
        onSelect(suggestion)
    }
}

#Preview("SearchResultsSheetView — Idle, Light") {
    SearchResultsSheetView(model: PlanningFixtures.planningCanvasModel(), target: .destination) { _ in }
        .environment(\.colorScheme, .light)
}

#Preview("SearchResultsSheetView — Results, Dark") {
    SearchResultsSheetPreviewHost()
        .environment(\.colorScheme, .dark)
}

private struct SearchResultsSheetPreviewHost: View {
    private let model = PlanningFixtures.planningCanvasModel()

    var body: some View {
        SearchResultsSheetView(model: model, target: .destination) { _ in }
            .task {
                model.destinationQuery = "Ham"
                model.searchDestination()
            }
    }
}
