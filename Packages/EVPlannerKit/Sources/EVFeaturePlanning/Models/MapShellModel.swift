import Foundation
import Observation
import MapKit
import EVCore
import EVDomain
import EVDesignSystem

/// Sheet-stage state machine and map-viewport bookkeeping for the map-first
/// shell (`docs/ui/UI_VISION.md`). Owns only shell-level state — the stage
/// enum, sheet detent, camera region, and the debounced "search charging
/// stations in the current viewport" trigger. Route/plan/search state itself
/// stays in the existing `PlanningCanvasModel`/`ChargingStationsModel`/
/// `RouteComparisonModel`; this model coordinates which of their outputs the
/// shell currently shows, it does not duplicate them.
///
/// Deliberately holds a `ChargingStationsModel` reference but no
/// `PlanningCanvasModel` reference: vehicle/connector selection stays
/// upstream in the composition root's view layer, and is never consulted
/// here — station discovery deliberately has no vehicle-connector filter of
/// its own. `docs/ui/UI_VISION.md`: "Alle Ladestationen im sichtbaren
/// Kartenausschnitt", not only ones compatible with the selected vehicle.
/// Searching with an empty connector list also happens to be the only path
/// `FindNearbyChargingStationsUseCase` caches.
@MainActor
@Observable
public final class MapShellModel {
    public enum Stage: Sendable, Equatable {
        /// Bottom Sheet state 1: search field, quick destinations, recents.
        case browsing
        /// Search field is active; the query has not yet resolved to results.
        case searching
        /// Resolved place results are being shown for the active query.
        case searchResults
        /// Bottom Sheet state 2: route summary with the primary "Go" action.
        case routePreview
        /// Bottom Sheet state 3: full route editing (stops, alternatives,
        /// provider/tariff rules).
        case editingRoute
        /// A charging station's detail card.
        case stationDetail(ChargingSiteID)
        /// Active turn-by-turn navigation: compact trip-in-progress controls.
        case navigating
    }

    public private(set) var stage: Stage = .browsing
    public var detent: EVSheetDetent = .compact
    public private(set) var cameraRegion: MKCoordinateRegion?
    public private(set) var isViewportTooLarge = false
    public var mapDisplayMode: MapDisplayMode = .standard
    public var showsTraffic = false

    private let chargingStationsModel: ChargingStationsModel
    @ObservationIgnored private var viewportTask: Task<Void, Never>?
    @ObservationIgnored private var viewportGeneration = 0
    @ObservationIgnored private var stageBeforeStationDetail: Stage?
    @ObservationIgnored private var detentBeforeStationDetail: EVSheetDetent?

    public init(chargingStationsModel: ChargingStationsModel) {
        self.chargingStationsModel = chargingStationsModel
    }

    /// The route lines the map draws. Planned alternatives belong to their
    /// planning sheet; everywhere else a running trip's route wins, so a
    /// refused or abandoned plan is never mistaken for the road ahead.
    public func mapRoutes(planned: [RouteCandidate], trip: RouteCandidate?) -> [RouteCandidate] {
        var visible = stage
        if case .stationDetail = stage { visible = stageBeforeStationDetail ?? .browsing }
        let running = trip.map { [$0] }
        return switch visible {
        case .routePreview, .editingRoute: planned
        case .navigating: running ?? []
        default: running ?? planned
        }
    }

    public func enterBrowsing() {
        stage = .browsing
        detent = .compact
    }

    public func enterSearching() {
        stage = .searching
        detent = .medium
    }

    /// Bottom Sheet search-results state: resolved places at medium height.
    public func enterSearchResults() {
        stage = .searchResults
        detent = .medium
    }

    /// Bottom Sheet navigation state: compact trip-in-progress controls.
    public func enterNavigating() {
        stage = .navigating
        detent = .compact
    }

    /// Ends navigation and starts a fresh Bottom Sheet browsing state.
    public func exitNavigating() {
        stage = .browsing
        detent = .compact
    }

    public func showRoutePreview() {
        stage = .routePreview
        detent = .medium
    }

    public func editRoute() {
        stage = .editingRoute
        detent = .expanded
    }

    public func showStationDetail(_ id: ChargingSiteID) {
        if case .stationDetail = stage {
            // Already viewing a different station's detail - keep the
            // originally saved return point rather than overwriting it with
            // `.stationDetail`.
        } else {
            stageBeforeStationDetail = stage
            detentBeforeStationDetail = detent
        }
        stage = .stationDetail(id)
        detent = .medium
    }

    /// Returns to whichever stage/detent was active before
    /// `showStationDetail(_:)` - without this, closing a station's detail
    /// card always fell back to `.browsing` no matter what the user had
    /// been doing (route preview, route editing), discarding that context
    /// even though the underlying route/plan state was untouched (review
    /// finding: "closing it always resets the shell to browsing"). Falls
    /// back to `.browsing`/`.compact` only if station detail was somehow
    /// entered without a saved return point (defensive, not expected in
    /// practice since `showStationDetail(_:)` always saves one).
    public func dismissStationDetail() {
        guard case .stationDetail = stage else { return }
        stage = stageBeforeStationDetail ?? .browsing
        detent = detentBeforeStationDetail ?? .compact
        stageBeforeStationDetail = nil
        detentBeforeStationDetail = nil
    }

    /// Cancels any in-flight debounce/search before this instance is
    /// deallocated — mirrors `PlanningCanvasModel`'s own teardown discipline
    /// for its search/planning tasks.
    public func cancelViewportSearch() {
        viewportTask?.cancel()
        viewportGeneration += 1
    }

    /// Debounces rapid map-pan/zoom updates (same generation-counter
    /// cancellation shape `PlanningCanvasModel`/`ChargingStationsModel`
    /// already use for search/plan requests) before re-searching —
    /// `docs/ui/UI_VISION.md`: "Alle Ladestationen im aktuellen Sichtfeld
    /// werden automatisch geladen und angezeigt," not on every intermediate
    /// gesture frame.
    public func viewportChanged(to region: MKCoordinateRegion) {
        cameraRegion = region
        viewportTask?.cancel()
        viewportGeneration += 1
        let generation = viewportGeneration
        let radius = Self.searchRadius(for: region)
        isViewportTooLarge = radius.wasCapped

        // Always search, even when capped: a very wide, zoomed-out viewport
        // still has real stations near its center worth showing, and
        // returning nothing there is worse than an incomplete-but-honest
        // result - `isViewportTooLarge` stays `true` so the sheet can still
        // tell the user coverage is capped and to zoom in for the rest
        // (review finding: capping stopped the search entirely, so a wide
        // viewport showed only whatever markers happened to be left over
        // from a previous, smaller viewport).
        viewportTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled, let self, generation == self.viewportGeneration else { return }
            let center = Coordinate(
                latitude: region.center.latitude,
                longitude: region.center.longitude
            )
            self.chargingStationsModel.search(
                near: center,
                radius: radius.distance,
                connectors: []
            )
        }
    }

    /// A radius that comfortably covers the visible viewport regardless of
    /// aspect ratio, derived from the region's own span rather than a fixed
    /// constant — panning out to a wide zoomed-out view should search wider,
    /// not silently miss stations outside a hardcoded radius.
    private static func searchRadius(for region: MKCoordinateRegion) -> (distance: Distance, wasCapped: Bool) {
        let metersPerDegreeLatitude = 111_320.0
        let latitudeSpanMeters = region.span.latitudeDelta * metersPerDegreeLatitude
        let longitudeSpanMeters = region.span.longitudeDelta * metersPerDegreeLatitude
            * cos(region.center.latitude * .pi / 180)
        let diagonal = (latitudeSpanMeters * latitudeSpanMeters + longitudeSpanMeters * longitudeSpanMeters).squareRoot()
        let requestedMeters = max(diagonal / 2, 1_000)
        let maximumMeters = 100_000.0
        return (.meters(min(requestedMeters, maximumMeters)), requestedMeters > maximumMeters)
    }
}
