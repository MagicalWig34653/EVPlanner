import SwiftUI
import EVDesignSystem

public struct BrowseSheetView<SavedRoutes: View, ProfileButton: View>: View {
    @Bindable private var model: PlanningCanvasModel
    private let isViewportTooLarge: Bool
    private let savedRoutes: SavedRoutes
    private let profileButton: ProfileButton
    private let onAddVehicle: (() -> Void)?

    /// - Parameter onAddVehicle: Non-nil while no car exists yet; shows the
    ///   setup hint that leads to the vehicle list.
    public init(model: PlanningCanvasModel, isViewportTooLarge: Bool = false, onAddVehicle: (() -> Void)? = nil, @ViewBuilder profileButton: () -> ProfileButton, @ViewBuilder savedRoutes: () -> SavedRoutes) {
        self.model = model
        self.isViewportTooLarge = isViewportTooLarge
        self.savedRoutes = savedRoutes()
        self.profileButton = profileButton()
        self.onAddVehicle = onAddVehicle
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.l) {
                HStack(alignment: .center, spacing: Spacing.s) {
                    EVSearchField(text: $model.destinationQuery, prompt: String(localized: "browse.search.prompt", bundle: .module), onSubmit: model.searchDestination)
                        .accessibilityLabel(String(localized: "browse.search.label", bundle: .module))
                        .accessibilityHint(String(localized: "browse.search.hint", bundle: .module))
                        .accessibilityIdentifier(EVAccessibilityID.Shell.searchField.rawValue)
                    profileButton
                }

                if let onAddVehicle {
                    Button(action: onAddVehicle) {
                        EVDisclosureRow(String(localized: "browse.vehicle.missing.title", bundle: .module), subtitle: String(localized: "browse.vehicle.missing.hint", bundle: .module), systemImage: "car.fill")
                    }
                    .buttonStyle(.plain)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier(EVAccessibilityID.Shell.addVehicleButton.rawValue)
                }

                if isViewportTooLarge {
                    Label(String(localized: "browse.viewportTooLarge", bundle: .module), systemImage: "arrow.down.right.and.arrow.up.left")
                        .font(Typography.caption).foregroundStyle(SemanticColor.secondaryText)
                }

                // Persistence is deliberately absent. All four chips are honest,
                // noninteractive placeholders; “More” has nothing to expand yet.
                ScrollView(.horizontal) {
                    HStack(spacing: Spacing.s) {
                        EVQuickAccessChip(title: String(localized: "browse.home.title", bundle: .module), subtitle: String(localized: "browse.home.empty", bundle: .module), systemImage: "house.fill")
                        EVQuickAccessChip(title: String(localized: "browse.work.title", bundle: .module), subtitle: String(localized: "browse.work.empty", bundle: .module), systemImage: "briefcase.fill")
                        EVQuickAccessChip(title: String(localized: "browse.favorites.title", bundle: .module), subtitle: String(localized: "browse.favorites.empty", bundle: .module), systemImage: "star.fill")
                        EVQuickAccessChip(title: String(localized: "browse.more.title", bundle: .module), systemImage: "ellipsis")
                    }
                }
                .scrollIndicators(.hidden)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier(EVAccessibilityID.Shell.quickAccessRow.rawValue)
                placeSection(title: String(localized: "browse.recents.title", bundle: .module), systemImage: "clock.fill") {
                    EVPlaceRow(title: String(localized: "browse.recents.empty", bundle: .module), subtitle: String(localized: "browse.recents.hint", bundle: .module), systemImage: "clock.arrow.circlepath")
                }
                VStack(alignment: .leading, spacing: Spacing.s) {
                    Label(String(localized: "browse.routes.title", bundle: .module), systemImage: "point.topleft.down.to.point.bottomright.curvepath.fill")
                        .font(Typography.headline).foregroundStyle(SemanticColor.primaryText)
                    savedRoutes
                }
            }
            .padding(Spacing.m)
        }
    }

    private func placeSection<Content: View>(title: String, systemImage: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Label(title, systemImage: systemImage).font(Typography.headline).foregroundStyle(SemanticColor.primaryText)
            VStack(spacing: Spacing.s) { content() }
        }
    }
}

public extension BrowseSheetView where ProfileButton == EmptyView {
    init(model: PlanningCanvasModel, isViewportTooLarge: Bool = false, onAddVehicle: (() -> Void)? = nil, @ViewBuilder savedRoutes: () -> SavedRoutes) {
        self.init(model: model, isViewportTooLarge: isViewportTooLarge, onAddVehicle: onAddVehicle, profileButton: { EmptyView() }, savedRoutes: savedRoutes)
    }
}

#Preview { BrowseSheetView(model: PlanningFixtures.planningCanvasModel(), profileButton: { Button(action: {}) { Image(systemName: "person.crop.circle").frame(width: 44, height: 44) } }) { Text(String(localized: "browse.routes.preview", bundle: .module)) } }
