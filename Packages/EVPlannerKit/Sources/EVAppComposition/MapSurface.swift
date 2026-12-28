import EVApplication
import EVCore
import EVDomain
import EVDesignSystem
import EVFeaturePlanning
import MapKit
import SwiftUI

/// The map layer plus its always-visible on-map controls (map-mode/traffic
/// menu). Pure display composition — `AppRootView` owns every model,
/// computed value, and callback this needs; `MapSurface` itself holds no
/// state beyond `mapShellModel`'s own (passed by reference, not copied).
/// Split out of `AppRootView` purely to keep that file's growth bounded as
/// the composition root gains more sheet/inspector states — no behavior
/// changed by this split.
struct MapSurface: View {
    @Binding var position: MapCameraPosition
    @Bindable var mapShellModel: MapShellModel
    let routes: [RouteCandidate]
    let selectedRouteID: RouteCandidateID?
    let stations: [DisclosedChargingStation]
    let plannedStopIDs: Set<ChargingSiteID>
    let preferredOrganizationIDs: Set<String>
    let prices: [ChargingSiteID: EffectivePrice]
    let onSelectStation: (DisclosedChargingStation) -> Void
    let onCameraChange: (MapCameraUpdateContext) -> Void

    @Namespace private var mapScope

    var body: some View {
        PlanningMapLayer(
            position: $position,
            mapDisplayMode: $mapShellModel.mapDisplayMode,
            showsTraffic: $mapShellModel.showsTraffic,
            routes: routes,
            selectedRouteID: selectedRouteID,
            stations: stations,
            plannedStopIDs: plannedStopIDs,
            preferredOrganizationIDs: preferredOrganizationIDs,
            prices: prices,
            onSelectStation: onSelectStation,
            onCameraChange: onCameraChange,
            scope: mapScope
        )
        // Only the map runs edge to edge; the controls below stay clear of
        // the status bar.
        .ignoresSafeArea()
        .overlay(alignment: .topTrailing) {
            VStack(spacing: Spacing.s) {
                MapLocationControl(scope: mapScope)
                EVMapControlMenu(
                    usesHybridStyle: Binding(
                        get: { mapShellModel.mapDisplayMode == .hybrid },
                        set: { mapShellModel.mapDisplayMode = $0 ? .hybrid : .standard }
                    ),
                    showsTraffic: $mapShellModel.showsTraffic,
                    standardTitle: String(localized: "app.map.standard", bundle: .module),
                    hybridTitle: String(localized: "app.map.hybrid", bundle: .module),
                    trafficTitle: String(localized: "app.map.traffic", bundle: .module),
                    accessibilityLabel: String(localized: "app.map.menu.label", bundle: .module),
                    accessibilityHint: String(localized: "app.map.menu.hint", bundle: .module),
                    accessibilityIdentifier: EVAccessibilityID.Shell.mapModeButton.rawValue
                )
            }
            .padding(Spacing.m)
        }
        .mapScope(mapScope)
    }
}
