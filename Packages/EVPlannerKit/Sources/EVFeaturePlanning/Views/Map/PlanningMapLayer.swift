import SwiftUI
import MapKit
import EVCore
import EVApplication
import EVDomain
import EVDesignSystem

/// The "my location" button, placed by the caller so it can share one column
/// with its own map controls. `scope` must be the one passed to the map.
public struct MapLocationControl: View {
    private let scope: Namespace.ID

    public init(scope: Namespace.ID) {
        self.scope = scope
    }

    public var body: some View {
        MapUserLocationButton(scope: scope)
            .buttonBorderShape(.circle)
            .accessibilityLabel(String(localized: "map.location.label", bundle: .module))
            .accessibilityHint(String(localized: "map.location.hint", bundle: .module))
            .accessibilityIdentifier(EVAccessibilityID.Shell.locationButton.rawValue)
    }
}

public struct PlanningMapLayer: View {
    @Binding private var position: MapCameraPosition
    @Binding private var mapDisplayMode: MapDisplayMode
    @Binding private var showsTraffic: Bool
    private let routes: [RouteCandidate]
    private let selectedRouteID: RouteCandidateID?
    private let stations: [DisclosedChargingStation]
    private let plannedStopIDs: Set<ChargingSiteID>
    private let preferredOrganizationIDs: Set<String>
    private let prices: [ChargingSiteID: EffectivePrice]
    private let onSelectStation: (DisclosedChargingStation) -> Void
    private let onSelectCluster: (StationAnnotation.Cluster) -> Void
    private let onCameraChange: (MapCameraUpdateContext) -> Void
    private let scope: Namespace.ID?
    @State private var visibleRegion = MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 0, longitude: 0), span: MKCoordinateSpan(latitudeDelta: 0.1, longitudeDelta: 0.1))

    public init(
        position: Binding<MapCameraPosition>,
        mapDisplayMode: Binding<MapDisplayMode>,
        showsTraffic: Binding<Bool>,
        routes: [RouteCandidate],
        selectedRouteID: RouteCandidateID?,
        stations: [DisclosedChargingStation],
        plannedStopIDs: Set<ChargingSiteID> = [],
        preferredOrganizationIDs: Set<String> = [],
        prices: [ChargingSiteID: EffectivePrice] = [:],
        onSelectStation: @escaping (DisclosedChargingStation) -> Void = { _ in },
        onSelectCluster: @escaping (StationAnnotation.Cluster) -> Void = { _ in },
        onCameraChange: @escaping (MapCameraUpdateContext) -> Void = { _ in },
        scope: Namespace.ID? = nil
    ) {
        self._position = position
        self._mapDisplayMode = mapDisplayMode
        self._showsTraffic = showsTraffic
        self.routes = routes
        self.selectedRouteID = selectedRouteID
        self.stations = stations
        self.plannedStopIDs = plannedStopIDs
        self.preferredOrganizationIDs = preferredOrganizationIDs
        self.prices = prices
        self.onSelectStation = onSelectStation
        self.onSelectCluster = onSelectCluster
        self.onCameraChange = onCameraChange
        self.scope = scope
    }

    public var body: some View {
        Map(position: $position, scope: scope) {
            ForEach(routes) { route in
                MapPolyline(coordinates: route.polyline.coordinates.map(\.mapCoordinate))
                    .stroke(route.id == selectedRouteID ? SemanticColor.accent : SemanticColor.secondaryText.opacity(0.7),
                            style: StrokeStyle(lineWidth: route.id == selectedRouteID ? 7 : 3, lineCap: .round, lineJoin: .round))
            }
            ForEach(annotations) { annotation in
                switch annotation {
                case let .station(station, category, detail):
                    Annotation(station.station.operatorIdentity.displayName, coordinate: station.station.coordinate.mapCoordinate) {
                        switch detail {
                        case .dot:
                            ChargingStationMarker(station: station, category: category, isDot: true) { onSelectStation(station) }
                        case .pin:
                            ChargingStationMarker(station: station, category: category) { onSelectStation(station) }
                        case let .labeled(price):
                            EVMapMarkerPill(title: station.station.operatorIdentity.displayName, subtitle: priceText(price), style: category.markerStyle, categoryLabel: category.accessibilityName) { onSelectStation(station) }
                        }
                    }
                case let .cluster(cluster):
                    Annotation(String(localized: "map.cluster.annotation", bundle: .module), coordinate: cluster.coordinate.mapCoordinate) {
                        EVMapClusterBadge(count: cluster.count, style: cluster.representativeCategory.markerStyle, categoryLabel: cluster.representativeCategory.accessibilityName) {
                            zoom(to: cluster)
                            onSelectCluster(cluster)
                        }
                    }
                }
            }
            UserAnnotation()
        }
        .mapStyle(mapStyle)
        .mapControls {
            MapCompass()
            MapScaleView()
        }
        .onMapCameraChange(frequency: .onEnd) { context in
            visibleRegion = context.region
            onCameraChange(context)
        }
        .accessibilityLabel(String(localized: "route.map.label", bundle: .module))
        .accessibilityValue(String(format: String(localized: "map.summary.format", bundle: .module), locale: .autoupdatingCurrent, routes.count, stations.count))
        .accessibilityIdentifier(EVAccessibilityID.Planning.routeMap.rawValue)
        // Same identifier-collapse bug class fixed elsewhere in this
        // refactor (`EVMapSheetShell`, `EVSearchField`, …): without
        // `.contain`, this container's own identifier/label absorbed every
        // `ChargingStationMarker`'s identifier, leaving individual station
        // markers unaddressable by VoiceOver/UI tests (review finding).
        .accessibilityElement(children: .contain)
    }

    private var mapStyle: MapStyle {
        switch mapDisplayMode {
        case .standard:
            .standard(elevation: .realistic, emphasis: .automatic, pointsOfInterest: .all, showsTraffic: showsTraffic)
        case .hybrid:
            .hybrid(elevation: .realistic, pointsOfInterest: .all, showsTraffic: showsTraffic)
        }
    }

    private var annotations: [StationAnnotation] {
        StationAnnotationBuilder.annotations(for: stations, in: visibleRegion.span, center: Coordinate(latitude: visibleRegion.center.latitude, longitude: visibleRegion.center.longitude), category: category(for:), price: { prices[$0] })
    }

    private func priceText(_ price: EffectivePrice?) -> String {
        EffectivePricePresentation.string(for: price, unavailable: String(localized: "map.station.price.unavailable", bundle: .module))
    }

    private func zoom(to cluster: StationAnnotation.Cluster) {
        let span = MKCoordinateSpan(latitudeDelta: max(visibleRegion.span.latitudeDelta / 3, 0.002), longitudeDelta: max(visibleRegion.span.longitudeDelta / 3, 0.002))
        position = .region(MKCoordinateRegion(center: cluster.coordinate.mapCoordinate, span: span))
    }

    private func category(for disclosed: DisclosedChargingStation) -> StationCategory {
        StationCategory.resolve(for: disclosed, plannedStopIDs: plannedStopIDs, preferredOrganizationIDs: preferredOrganizationIDs)
    }
}

private extension Coordinate {
    var mapCoordinate: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: latitude, longitude: longitude) }
}

#Preview("PlanningMapLayer — Route and stations, Light") {
    PlanningMapLayer(
        position: .constant(.automatic),
        mapDisplayMode: .constant(.standard), showsTraffic: .constant(false),
        routes: [PlanningFixtures.routeCandidate, PlanningFixtures.alternativeRouteCandidate],
        selectedRouteID: PlanningFixtures.routeCandidate.id,
        stations: PlanningFixtures.disclosedStations
    )
    .environment(\.colorScheme, .light)
}

#Preview("PlanningMapLayer — Route and stations, Dark") {
    PlanningMapLayer(
        position: .constant(.automatic),
        mapDisplayMode: .constant(.standard), showsTraffic: .constant(false),
        routes: [PlanningFixtures.routeCandidate, PlanningFixtures.alternativeRouteCandidate],
        selectedRouteID: PlanningFixtures.routeCandidate.id,
        stations: PlanningFixtures.disclosedStations
    )
    .environment(\.colorScheme, .dark)
}

#Preview("PlanningMapLayer — Empty") {
    PlanningMapLayer(
        position: .constant(.automatic),
        mapDisplayMode: .constant(.standard), showsTraffic: .constant(false),
        routes: [],
        selectedRouteID: nil,
        stations: []
    )
}
