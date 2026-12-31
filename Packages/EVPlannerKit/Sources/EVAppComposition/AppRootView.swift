import SwiftUI
import MapKit
import EVCore
import EVDomain
import EVApplication
import EVPersistence
import EVMapKitAdapters
import EVChargingAPIClient
@_exported import EVDesignSystem
import EVFeaturePlanning
import EVFeatureTrip
import EVFeatureLibrary
import EVFeatureSettings
import SwiftData

/// The app's composition root and, since the UI-vision refactor
/// (`docs/ui/UI_VISION.md`, `docs/adr/0026`), the map-first shell itself:
/// `EVMapSheetShell` wraps a `PlanningMapLayer` map slot and a sheet slot
/// whose content is chosen from `activeTripModel.state` (navigation always
/// takes priority when a trip is active) and `mapShellModel.stage`
/// otherwise. There is deliberately no `TabView` and no dashboard screen —
/// see ADR-0026 for why that structure was removed.
///
/// `EVDesignSystem` is re-exported (`@_exported import`) so `EVAccessibilityID`
/// is reachable through `import EVAppComposition` alone — the only package
/// product this project exports (`ADR-0001`'s composition-root rule) — giving
/// `EVPlannerUITests` type-safe accessibility-identifier selectors without a
/// second exported product.
///
/// All seven models are built once via `@State`'s `initialValue:` — SwiftUI
/// preserves `@State` by this view's identity across re-renders, so
/// `AppRootView.init()` running again does not construct a second
/// `PersistenceStore`/model set.
public struct AppRootView: View {
    @State private var planningModel: PlanningCanvasModel
    @State private var chargingStationsModel: ChargingStationsModel
    @State private var routeComparisonModel: RouteComparisonModel
    @State private var activeTripModel: ActiveTripModel
    @State private var mapShellModel: MapShellModel
    @State private var profileModel: ProfileModel
    @State private var savedRoutesModel: SavedRoutesModel
    /// The frozen revision behind the current trip, for the map.
    @State private var tripRevision: TripPlanRevision?
    private let tripPlans: any TripPlanRepository

    // Never `.automatic`: that camera refits to the station markers, whose
    // clustering follows the camera, so without a location the two chase each
    // other forever and freeze the app.
    @State private var cameraPosition: MapCameraPosition = .region(MKCoordinateRegion(
        center: CLLocationCoordinate2D(latitude: 51.2, longitude: 10.4),
        span: MKCoordinateSpan(latitudeDelta: 9, longitudeDelta: 9)
    ))
    @State private var currentCoordinate: Coordinate?
    @State private var displayedStations: [DisclosedChargingStation] = []
    @State private var currentRouteRequest: RouteRequest?
    @State private var currentConstraint: PlannerConstraint?
    @State private var profileEntry: ProfileEntry?
    @State private var actionErrorMessage: String?
    @State private var isPersistingRoute = false
    @State private var stationDetailPrices: [ChargingSiteID: EffectivePrice] = [:]

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    private let persistPlannedTrip: PersistPlannedTripUseCase
    private let locationPort: LocationPort
    private let reverseGeocoding: ReverseGeocodingPort
    private let resolveStationPrices: ResolveStationPricesUseCase

    public init() {
        let container: ModelContainer
        do {
            container = try PersistenceContainerFactory.makeContainer()
        } catch {
            // Accepted, temporary scaffolding (Codex review, Slice 5) - a real
            // disk/schema/migration failure here should surface as a
            // recoverable degraded root state with diagnostics, not
            // terminate the app. No such state exists yet; deferred rather
            // than built under review-fix time pressure. Unchanged by this
            // UI refactor.
            fatalError("Failed to initialize the local persistence store: \(error)")
        }
        let store = PersistenceStore(modelContainer: container)
        let configuration = AppConfiguration()

        let planning = PlanningCanvasComposer.makeModel(persistenceStore: store)
        let chargingStations = ChargingStationsComposer.makeModel(persistenceStore: store, configuration: configuration)
        let routeComparison = PlanTripComposer.makeModel(persistenceStore: store, configuration: configuration)
        // `ActiveTripSession` is owned here, by the composition root, not by
        // `ActiveTripModel`/`SavedRoutesModel` or any view — it must outlive
        // sheet/scene dismissal (01-MODULES.md). `SavedRoutesComposer`
        // shares this exact instance so starting navigation from the saved-
        // routes list updates the same session `ActiveTripModel` observes.
        //
        // Known, accepted limitation (Codex review, Slice 10, unchanged by
        // this refactor): a *second* window (iPad Stage Manager, or any
        // macOS window before Slice 14's real workstation composition
        // exists) gets its own `ActiveTripSession` instance here, not a
        // single instance shared across scenes. Single-window iOS, this
        // project's primary target, is unaffected.
        let session = ActiveTripSession()
        let activeTrip = ActiveTripComposer.makeModel(session: session, persistenceStore: store, configuration: configuration)
        let profile = ProfileComposer.makeModel(persistenceStore: store)
        let savedRoutes = SavedRoutesComposer.makeModel(session: session, persistenceStore: store)

        _planningModel = State(initialValue: planning)
        _chargingStationsModel = State(initialValue: chargingStations)
        _routeComparisonModel = State(initialValue: routeComparison)
        _activeTripModel = State(initialValue: activeTrip)
        _mapShellModel = State(initialValue: MapShellModel(chargingStationsModel: chargingStations))
        _profileModel = State(initialValue: profile)
        _savedRoutesModel = State(initialValue: savedRoutes)
        tripPlans = store

        persistPlannedTrip = PersistPlannedTripUseCase(tripPlans: store, clock: configuration.clock)
        locationPort = configuration.location
        reverseGeocoding = MKReverseGeocodingAdapter()
        resolveStationPrices = ResolveStationPricesUseCase(personalTariffs: store)
    }

    // SwiftUI's type-checker times out ("unable to type-check this
    // expression in reasonable time") once too many `.onChange`/`.task`/
    // `.alert` modifiers chain directly off `body`'s single expression -
    // hit in practice once the `defaultOptimizationProfileID` watcher
    // pushed the chain past ~14 modifiers. Splitting the chain across
    // `body` and `shellWithCoreSync` is a mechanical workaround for that
    // compiler limit, not a change in behavior: every modifier still
    // applies to the same view in the same order.
    public var body: some View {
        shellWithCoreSync
            .onChange(of: profileModel.preferences.navigation.defaultOptimizationProfileID) { _, profileID in
                // A dedicated watcher, not folded into the `profileModel.state
                // == .loaded` handler above: that only fires once, when Profile
                // first finishes loading. Editing "Default mode" in Profile's
                // Navigation screen later in the same session changed
                // `preferences.navigation.defaultOptimizationProfileID` without
                // `state` transitioning again, so the newly saved default never
                // took effect until the next app launch (review finding). This
                // also covers the initial-load case: `UserPreferences()`'s
                // default is `nil`, so the first non-nil value `load()` assigns
                // already triggers this `onChange` once.
                guard let profileID else { return }
                routeComparisonModel.selectProfile(id: profileID)
            }
            // `profileModel.preferences.map` is the persisted source of
            // truth; `mapShellModel.mapDisplayMode`/`.showsTraffic` are the
            // map's own live display state. This keeps the map itself
            // reflecting an edit made in Profile's "App-Einstellungen"
            // screen immediately - not only after the Profile sheet is
            // dismissed - covering both the initial `profileModel.load()`
            // and any later in-session edit with one handler. The mirrored
            // handlers below (`mapShellModel.mapDisplayMode`/`.showsTraffic`)
            // push the opposite direction and persist; both sides guard on
            // equality before writing, so this can never loop.
            .onChange(of: profileModel.preferences.map) { _, mapPreferences in
                if mapShellModel.mapDisplayMode != mapPreferences.displayMode { mapShellModel.mapDisplayMode = mapPreferences.displayMode }
                if mapShellModel.showsTraffic != mapPreferences.showsTraffic { mapShellModel.showsTraffic = mapPreferences.showsTraffic }
            }
            .onChange(of: mapShellModel.mapDisplayMode) { _, value in
                guard profileModel.state == .loaded,
                      profileModel.preferences.map.displayMode != value else { return }
                profileModel.preferences.map.displayMode = value
                Task { await profileModel.savePreferences() }
            }
            .onChange(of: mapShellModel.showsTraffic) { _, value in
                guard profileModel.state == .loaded,
                      profileModel.preferences.map.showsTraffic != value else { return }
                profileModel.preferences.map.showsTraffic = value
                Task { await profileModel.savePreferences() }
            }
            // Starting navigation must always land on the compact
            // navigation detent, regardless of which stage/detent the
            // planning flow was on when "Go" was pressed (review finding:
            // "starting navigation from route preview leaves the sheet at
            // the route-preview detent"). `.failed` also routes to the
            // `.navigating` stage, not just `.active`: `NavigationSheetView`
            // itself renders that failure state (with its own Dismiss
            // action), and falling back to `planningInspectorContent`
            // instead would silently drop that error UI.
            .onChange(of: activeTripModel.state) { _, state in
                switch state {
                case .active, .failed: mapShellModel.enterNavigating()
                case .noActiveTrip: if mapShellModel.stage == .navigating { mapShellModel.exitNavigating() }
                }
            }
            // The sidebar list stays on screen, so it has to be told when a
            // trip starts or ends. Progress updates leave this flag alone.
            .onChange(of: activeTripModel.isTripRunning) { _, isRunning in
                // The plans compared before an ended trip are stale.
                if !isRunning { routeComparisonModel.reset() }
                Task { await savedRoutesModel.load() }
            }
            .task(id: activeTripModel.tripRevisionID) {
                guard let id = activeTripModel.tripRevisionID else {
                    tripRevision = nil
                    return
                }
                tripRevision = try? await tripPlans.fetchRevision(id: id)
            }
            // Every viewport pan/zoom re-searches nearby stations, which
            // transitions `chargingStationsModel.state` back to `.loading`
            // - reading `displayedStations` straight from that state made
            // every existing marker vanish for the duration of each network
            // request (review finding: "panning the map removes all
            // existing station markers during loading"). Keep the last
            // successfully loaded set visible through `.loading`, and only
            // through `.failed` do the same (a degraded-but-present state,
            // not silently empty).
            .onChange(of: chargingStationsModel.state) { _, state in
                if case let .loaded(stations) = state { displayedStations = stations }
            }
            .alert(
                String(localized: "app.error.title", bundle: .module),
                isPresented: Binding(get: { actionErrorMessage != nil }, set: { if !$0 { actionErrorMessage = nil } }),
                presenting: actionErrorMessage
            ) { _ in
                Button(String(localized: "app.error.dismiss", bundle: .module), role: .cancel) {}
            } message: { message in
                Text(message)
            }
    }

    private var shellWithCoreSync: some View {
        EVMapSheetShell(
            detent: $mapShellModel.detent,
            isInspectorPresented: inspectorPresentedBinding,
            sidebar: { sidebarContent },
            map: { mapLayer },
            inspector: { inspectorContent }
        )
            .task { await bootstrap() }
            // `PlanningCanvasModel.SearchState` has no `.loaded` case of its
            // own - it returns to `.idle` once `destinationResults` is
            // populated (see that model's own doc comment). Distinguishing
            // "still searching" from "results ready" at the shell-stage
            // level (`UI_VISION.md`'s separate "aktive Suche"/
            // "Suchergebnisse" states) therefore needs both signals: this
            // handler enters `.searching` while a query is in flight or
            // failed, and the results `.onChange` below promotes to
            // `.searchResults` once something is actually there to show.
            .onChange(of: planningModel.destinationSearchState) { _, state in
                guard mapShellModel.stage == .searching || mapShellModel.stage == .searchResults || state != .idle else { return }
                switch state {
                case .searching, .failed: mapShellModel.enterSearching()
                case .idle: if planningModel.destinationResults.isEmpty { mapShellModel.enterSearching() }
                }
            }
            .onChange(of: planningModel.destinationResults) { _, results in
                guard mapShellModel.stage == .searching || mapShellModel.stage == .searchResults else { return }
                if results.isEmpty { mapShellModel.enterSearching() } else { mapShellModel.enterSearchResults() }
            }
            .onChange(of: planningModel.destinationQuery) { _, query in
                if query.isEmpty, mapShellModel.stage == .searching || mapShellModel.stage == .searchResults { mapShellModel.enterBrowsing() }
            }
            // `ProfileModel` owns the car list and the choice; planning only
            // mirrors it. A route already on screen is replanned whenever the
            // car it was computed with is switched or changed.
            .onChange(of: chosenVehicle) { _, vehicle in
                planningModel.apply(vehicleProfiles: profileModel.vehicles, selectedVehicleID: vehicle?.id)
                guard vehicle != nil, currentRouteRequest != nil || mapShellModel.stage == .routePreview else { return }
                replanRoute()
            }
    }

    private var chosenVehicle: VehicleProfile? {
        profileModel.vehicles.first { $0.id == profileModel.selectedVehicleID }
    }

    /// `nil` once a car exists, which hides the setup hint.
    private var addVehicleAction: (() -> Void)? {
        guard profileModel.state == .loaded, profileModel.vehicles.isEmpty else { return nil }
        return { openProfile(vehicles: true) }
    }

    /// Where the profile sheet starts; carried as the sheet's item so the
    /// sheet never reads a stale value on first presentation.
    private enum ProfileEntry: String, Identifiable {
        case overview, vehicles
        var id: String { rawValue }
    }

    private func openProfile(vehicles: Bool = false) {
        profileEntry = vehicles ? .vehicles : .overview
    }

    // MARK: - Map

    private var mapLayer: some View {
        MapSurface(
            position: $cameraPosition,
            mapShellModel: mapShellModel,
            routes: mapRoutes,
            selectedRouteID: showsTripRoute ? tripRevision?.route?.id : plannedOutcome?.selectedRouteID,
            stations: displayedStations,
            plannedStopIDs: plannedStopIDs,
            preferredOrganizationIDs: preferredOrganizationIDs,
            prices: chargingStationsModel.prices,
            onSelectStation: { station in
                chargingStationsModel.select(station)
                mapShellModel.showStationDetail(station.id)
            },
            onCameraChange: { context in
                mapShellModel.viewportChanged(to: context.region)
            }
        )
    }

    // MARK: - Sheet content

    private func showRunningTrip() {
        activeTripModel.clearFailure()
        mapShellModel.enterNavigating()
    }

    /// Planning stays usable next to a running trip on iPad and Mac, so the
    /// sidebar has to offer the way back once the trip view is gone.
    @ViewBuilder
    private var backToTripRow: some View {
        if activeTripModel.isTripRunning, mapShellModel.stage != .navigating {
            Button { showRunningTrip() } label: {
                EVDisclosureRow(String(localized: "app.backToTrip", bundle: .module), systemImage: "car.fill")
            }
            .buttonStyle(.plain).frame(minHeight: 44)
            .accessibilityIdentifier(EVAccessibilityID.Shell.backToTripButton.rawValue)
            .padding(.horizontal, Spacing.m)
        }
    }

    @ViewBuilder
    private var sidebarContent: some View {
        VStack(spacing: 0) {
            backToTripRow
            if mapShellModel.stage == .searching || mapShellModel.stage == .searchResults {
                SearchResultsSheetView(model: planningModel, target: .destination) { destinationSelected($0) }
            } else if usesSidebarLayout {
                // iPad-regular/macOS: profile stays a dedicated sidebar row
                // above browse content, per `UI_VISION.md`'s "auf iPad mit
                // regulärer Breite und auf macOS ist er ein Eintrag in der
                // Seitenleiste" - unlike iPhone compact, this pass's target
                // mockup does not move it beside the search field here.
                VStack(spacing: 0) {
                    Button { openProfile() } label: {
                        EVDisclosureRow(String(localized: "app.profile", bundle: .module), systemImage: "person.crop.circle.fill")
                    }
                    .buttonStyle(.plain).frame(minHeight: 44)
                    .accessibilityLabel(String(localized: "app.profile", bundle: .module))
                    .accessibilityHint(String(localized: "app.profile.hint", bundle: .module))
                    .accessibilityIdentifier(EVAccessibilityID.Shell.profileButton.rawValue)
                    .padding(.horizontal, Spacing.m)
                    BrowseSheetView(model: planningModel, isViewportTooLarge: mapShellModel.isViewportTooLarge, onAddVehicle: addVehicleAction) { savedRoutesBrowseContent }
                }
            } else {
                // iPhone compact: profile sits beside the search field inside
                // the Bottom Sheet's header row, per the newest iOS target
                // mockup - no longer a floating
                // control over the map.
                BrowseSheetView(
                    model: planningModel, isViewportTooLarge: mapShellModel.isViewportTooLarge,
                    onAddVehicle: addVehicleAction,
                    profileButton: { compactProfileButton }
                ) { savedRoutesBrowseContent }
            }
        }
        .animation(Motion.sheetTransition(reduceMotion: reduceMotion), value: mapShellModel.stage)
        // Presenting the profile sheet from *within* the already-presented
        // persistent bottom sheet (`EVMapSheetShell`'s own `.sheet(isPresented:
        // .constant(true))`) - not as a second, sibling `.sheet()` on the
        // shell itself - is the standard, reliable "sheet from a sheet"
        // SwiftUI pattern. A second independent `.sheet()` modifier attached
        // to the shell's own return value did not reliably present while
        // the shell's persistent sheet was already showing (observed
        // empirically via a UI test during the map-first shell integration).
        .sheet(item: $profileEntry) { profileSheet($0) }
    }

    @ViewBuilder
    private var inspectorContent: some View {
        if mapShellModel.stage == .navigating { NavigationSheetView(model: activeTripModel) }
        else {
            planningInspectorContent
                // Compact width swaps the sidebar content out for the
                // inspector, taking its profile sheet with it.
                .sheet(item: usesSidebarLayout ? .constant(nil) : $profileEntry) { profileSheet($0) }
        }
    }

    @ViewBuilder private var planningInspectorContent: some View {
        switch mapShellModel.stage {
        case .browsing, .searching, .searchResults, .navigating: EmptyView()
        case .routePreview:
            routePreviewContent
        case .editingRoute:
            routeEditContent
        case let .stationDetail(stationID):
            stationDetailContent(stationID)
        }
    }

    @ViewBuilder
    private var routePreviewContent: some View {
        switch routeComparisonModel.state {
        case .idle, .planning:
            if currentRouteRequest == nil {
                // `planFullTrip()` never started a plan - most commonly
                // because the current-location read failed/was denied and
                // no origin is selected. Rendering a spinner here looked
                // identical to a slow network call and never recovered
                // (review finding: "denied or unavailable location access
                // leaves destination-first planning stuck on an endless
                // loading sheet").
                if let addVehicleAction {
                    EVErrorStateView(
                        title: String(localized: "app.error.noVehicle.title", bundle: .module),
                        message: String(localized: "app.error.noVehicle", bundle: .module),
                        retryTitle: String(localized: "app.error.noVehicle.action", bundle: .module),
                        retryAction: addVehicleAction
                    )
                } else {
                    EVErrorStateView(
                        message: missingPlanningRequirementMessage,
                        retryTitle: String(localized: "app.error.retry", bundle: .module),
                        retryAction: { Task { await retryPlanning() } }
                    )
                }
            } else {
                EVLoadingStateView()
            }
        case let .failed(failure):
            EVErrorStateView(message: failure.message, retryAction: replanRoute)
        case .loaded:
            if let request = currentRouteRequest, let result = selectedProfileResult {
                RouteSummarySheetView(
                    request: request,
                    result: result,
                    // No composition-level source for the true destination
                    // arrival SoC exists (`ChargingStopPlan` only carries
                    // per-stop values, not a final-leg projection) - honest
                    // `nil` rather than the last stop's *departure* SoC,
                    // which is commonly the ~80% charge target, not the
                    // level remaining after the final drive (review
                    // finding: "the displayed destination SoC is actually
                    // the last charger's departure SoC").
                    arrivalStateOfCharge: nil,
                    vehicleName: planningModel.vehicleProfiles.first { $0.id == request.vehicleProfileID }?.name,
                    onGo: { Task { await startNavigation(request: request, result: result) } },
                    onSave: { Task { await saveRoute(request: request, result: result) } },
                    onEdit: { mapShellModel.editRoute() }
                )
                // Neither action had an in-flight guard, so a rapid double
                // tap fired two unstructured `Task`s that each persisted and
                // could each start a separate durable `TripPlan` (review
                // finding: "the Go action has no in-flight guard ... every
                // invocation creates a new durable plan before starting
                // it"). `isPersistingRoute` (set in `startNavigation`/
                // `saveRoute` below) disables both actions for the duration
                // of the persist call.
                // Not while an alternative is still being planned: Go and
                // Save would act on the previous one.
                .disabled(isPersistingRoute || routeComparisonModel.pendingRouteID != nil)
            } else {
                EVLoadingStateView()
            }
        }
    }

    @ViewBuilder
    private var routeEditContent: some View {
        if case let .failed(failure) = routeComparisonModel.state {
            EVErrorStateView(message: failure.message, retryAction: replanRoute)
        } else if let request = currentRouteRequest, let result = selectedProfileResult, let outcome = plannedOutcome {
            RouteEditSheetView(
                request: request,
                result: result,
                profileResults: outcome.results,
                selectedProfileID: routeComparisonModel.selectedProfileID,
                alternatives: outcome.routes.map { RouteEnergyPreviewRow(candidate: $0.candidate, envelope: $0.envelope) },
                selectedAlternativeID: outcome.selectedRouteID,
                pendingAlternativeID: routeComparisonModel.pendingRouteID,
                alternativeFailureMessage: routeComparisonModel.routeSelectionFailure?.message,
                vehicle: selectedVehicle,
                startingStateOfCharge: planningModel.startingStateOfCharge,
                // No composition-level source for estimated remaining range
                // or provider/tariff rule summaries yet - honest `nil`
                // rather than fabricated values (matches Codex's own
                // documented omissions for the equivalent station-detail
                // fields).
                estimatedRange: nil,
                providerRuleSummary: nil,
                tariffRuleSummary: nil,
                onSelectAlternative: { row in routeComparisonModel.selectRoute(id: row.id) },
                onSelectProfile: { routeComparisonModel.selectProfile(id: $0) },
                onOpenVehicle: { openProfile(vehicles: true) },
                onDone: {
                    // Leaving drops an alternative that is not planned yet, so
                    // the summary and the map keep showing the same route.
                    routeComparisonModel.selectRoute(id: outcome.selectedRouteID)
                    mapShellModel.showRoutePreview()
                }
            )
        } else {
            EVLoadingStateView()
        }
    }

    @ViewBuilder
    private func stationDetailContent(_ stationID: ChargingSiteID) -> some View {
        if let station = chargingStationsModel.selectedStation, station.id == stationID {
            StationDetailSheetView(
                station: station,
                // No tariff *object* is surfaced here (only the resolved
                // `EffectivePrice`) - picking out which specific
                // `PersonalTariff` applied would duplicate
                // `EffectivePriceResolver`'s own matching logic in this view,
                // which this codebase's "no business logic in SwiftUI" rule
                // forbids. Honest `nil`.
                personalTariff: nil,
                distance: currentCoordinate?.greatCircleDistance(to: station.station.coordinate),
                // The map-wide price (computed with `country: nil`, see
                // `PlanningMapLayer`) only ever reflects country-unscoped
                // tariffs. Once this station's own country is resolved,
                // `stationDetailPrices` supersedes it so a country-scoped
                // personal tariff can apply here too - the one place a user
                // actually decides whether a tariff matched.
                price: stationDetailPrices[station.id] ?? chargingStationsModel.prices[station.id],
                // `onAddToRoute` is omitted (defaults to `nil`, hiding the
                // control): no use case exists yet to insert an arbitrary
                // station into an already-planned route (Slice 8/9's own
                // documented "no excludedStationIDs"/waypoint-addition
                // boundary) - showing an enabled button that silently does
                // nothing was the actual bug (review finding: "'Add to
                // route' performs no insertion despite its label and
                // VoiceOver hint claiming otherwise").
                onDismiss: {
                    chargingStationsModel.clearSelection()
                    mapShellModel.dismissStationDetail()
                }
            )
            .task(id: station.id) { await resolveStationDetailPrice(for: station) }
        } else {
            EVLoadingStateView()
        }
    }

    /// One reverse-geocode plus one price resolution for the single station
    /// currently shown in detail - not run for every station in the
    /// viewport, and only once per station (guarded below), matching
    /// `ResolveStationPricesUseCase`'s own doc comment on why the map layer
    /// itself always passes `country: nil`.
    private func resolveStationDetailPrice(for station: DisclosedChargingStation) async {
        guard stationDetailPrices[station.id] == nil else { return }
        do {
            let country: ISOCountryCode? = if let stated = station.station.country {
                stated
            } else {
                try await reverseGeocoding.countryCode(at: station.station.coordinate)
            }
            let resolved = try await resolveStationPrices.prices(for: [station.station], country: country, asOf: Date())
            stationDetailPrices[station.id] = resolved[station.id]
        } catch is CancellationError {
            // Station detail was dismissed before this resolved - nothing to store.
        } catch {
            // Reverse geocoding or price resolution failed - `price` stays
            // `nil`/falls back to the map-wide value already passed above,
            // never a fabricated one.
        }
    }

    private var missingPlanningRequirementMessage: String {
        if currentCoordinate == nil {
            return String(localized: "app.error.noLocation", bundle: .module)
        }
        if selectedVehicle == nil {
            return String(localized: "app.error.noVehicle", bundle: .module)
        }
        return String(localized: "app.error.unexpected", bundle: .module)
    }

    private func retryPlanning() async {
        if currentCoordinate == nil {
            await refreshCurrentLocation()
        }
        replanRoute()
    }

    private var compactProfileButton: some View {
        Button(action: { openProfile() }) {
            Image(systemName: "person.crop.circle.fill")
                .font(.title2)
                .foregroundStyle(SemanticColor.accent)
                .frame(width: 44, height: 44)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(localized: "app.profile", bundle: .module))
        .accessibilityHint(String(localized: "app.profile.hint", bundle: .module))
        .accessibilityIdentifier(EVAccessibilityID.Shell.profileButton.rawValue)
    }

    private var savedRoutesBrowseContent: some View {
        SavedRoutesView(model: savedRoutesModel) { _ in actionErrorMessage = String(localized: "app.error.savedRouteOpenUnavailable", bundle: .module) }
            .frame(minHeight: 120)
    }

    private func profileSheet(_ entry: ProfileEntry) -> some View {
        ProfileSheetView(model: profileModel, opensVehicles: entry == .vehicles) {
            SavedRoutesView(model: savedRoutesModel) { _ in
                // Loading a saved plan's frozen route back into
                // `PlanningCanvasModel`/`RouteComparisonModel` state has no
                // supporting use case yet, and `TripPlanRevision` does not
                // persist the original `RouteRequest` (origin/destination
                // names/dates) needed to rebuild one - deliberately
                // deferred. Silently dismissing Profile as if "open" had
                // done something was itself the bug (review finding: "the
                // composition callback merely dismisses Profile and
                // discards the selected plan" despite advertising an open
                // action) - an honest, explicit message instead, matching
                // this refactor's "Add to Route"/"Share" precedent of never
                // presenting a working-looking control that silently does
                // nothing.
                actionErrorMessage = String(localized: "app.error.savedRouteOpenUnavailable", bundle: .module)
            }
        }
    }

    // MARK: - Actions

    private func bootstrap() async {
        await planningModel.onAppear()
        await activeTripModel.resume()
        // `resume()` may have completed stale plans the list already read.
        await savedRoutesModel.load()
        // Loaded eagerly, not only when the user opens Profile: the map
        // layer's "preferred provider" markers derive from
        // `profileModel.tariffs`, so leaving this to `ProfileSheetView`'s
        // own `.task` meant markers changed identity merely because the
        // user had opened Profile at least once (review finding:
        // "'preferred provider' markers ... remain empty until Profile has
        // been opened").
        async let profileLoad: Void = profileModel.load()
        await refreshCurrentLocation()
        await profileLoad
    }

    /// `LocationPort.currentCoordinate()` is a single one-shot read (see its
    /// own doc comment), not a live stream - this is called once at launch
    /// and again whenever the user taps the map's recenter control, matching
    /// `docs/ui/UI_VISION.md`'s "start = current location" flow. A
    /// continuously-updating position dot is out of this pass's scope.
    ///
    /// - Parameter notifyOnFailure: Surface a failure via `actionErrorMessage`.
    ///   `false` for the silent, best-effort bootstrap call (an alert at
    ///   launch before the user has done anything would be intrusive); `true`
    ///   for the explicit recenter-button tap, where `try?` previously
    ///   discarded the error entirely and the button appeared simply broken
    ///   (review finding: "recenter failures are silently swallowed").
    private func refreshCurrentLocation(notifyOnFailure: Bool = false) async {
        let coordinate: Coordinate
        do {
            coordinate = try await locationPort.currentCoordinate()
        } catch {
            if notifyOnFailure { actionErrorMessage = String(localized: "app.error.noLocation", bundle: .module) }
            return
        }
        currentCoordinate = coordinate
        if planningModel.selectedOrigin == nil {
            planningModel.selectedOrigin = PlaceSuggestion(
                name: String(localized: "app.currentLocation", bundle: .module),
                coordinate: coordinate
            )
        }
        withAnimation(Motion.stateChange(reduceMotion: reduceMotion)) {
            cameraPosition = .region(
                MKCoordinateRegion(
                    center: CLLocationCoordinate2D(latitude: coordinate.latitude, longitude: coordinate.longitude),
                    span: MKCoordinateSpan(latitudeDelta: 0.2, longitudeDelta: 0.2)
                )
            )
        }
    }

    private func destinationSelected(_ suggestion: PlaceSuggestion) {
        planningModel.selectedDestination = suggestion
        planningModel.destinationQuery = suggestion.name
        planningModel.cancelSearch(.destination)
        mapShellModel.showRoutePreview()
        replanRoute()
    }

    /// One run for the chosen destination: the lines on the map and the
    /// result in the sheet come from the same directions answer.
    private func replanRoute() {
        guard let planned = DestinationPlanning.start(
            planning: planningModel,
            comparison: routeComparisonModel,
            preferences: profileModel.preferences.navigation
        ) else { return }
        currentRouteRequest = planned.request
        currentConstraint = planned.constraint
    }

    /// Persists the plan and immediately starts navigation. A persistence
    /// failure now surfaces via `actionErrorMessage` instead of being
    /// silently swallowed (review finding: "persistence failure is silent,
    /// and Save falsely transitions to browsing as if it succeeded"). A
    /// `StartNavigationUseCase` failure already lands in
    /// `activeTripModel.state` via `ActiveTripModel.start`, which
    /// `NavigationSheetView` renders - that path was already correct and is
    /// unchanged.
    private func startNavigation(request: RouteRequest, result: PlanTripUseCase.ProfileResult) async {
        guard !isPersistingRoute, let constraint = currentConstraint else { return }
        // Refused before persisting, so no unused route is left behind.
        guard !activeTripModel.isTripRunning else {
            activeTripModel.refuseStart()
            // A notice that is already up does not change the state again.
            mapShellModel.enterNavigating()
            return
        }
        isPersistingRoute = true
        defer { isPersistingRoute = false }
        do {
            let plan = try await persistPlannedTrip.persist(request: request, constraint: constraint, result: result)
            await activeTripModel.start(planID: plan.id)
        } catch {
            actionErrorMessage = String(localized: "app.error.persistFailed", bundle: .module)
        }
    }

    private func saveRoute(request: RouteRequest, result: PlanTripUseCase.ProfileResult) async {
        guard !isPersistingRoute else { return }
        guard let constraint = currentConstraint else {
            actionErrorMessage = String(localized: "app.error.persistFailed", bundle: .module)
            return
        }
        isPersistingRoute = true
        defer { isPersistingRoute = false }
        do {
            _ = try await persistPlannedTrip.persist(request: request, constraint: constraint, result: result)
            if activeTripModel.isTripRunning { showRunningTrip() } else { mapShellModel.enterBrowsing() }
        } catch {
            actionErrorMessage = String(localized: "app.error.persistFailed", bundle: .module)
        }
    }

    // MARK: - Derived state

    private var selectedVehicle: VehicleProfile? {
        planningModel.vehicleProfiles.first { $0.id == planningModel.selectedVehicleID }
    }

    private var usesSidebarLayout: Bool {
        #if os(macOS)
        true
        #else
        horizontalSizeClass == .regular
        #endif
    }

    private var inspectorPresentedBinding: Binding<Bool> {
        Binding(get: { isInspectorPresented }, set: { presented in if !presented, case .noActiveTrip = activeTripModel.state { mapShellModel.enterBrowsing() } })
    }

    /// Reads only `mapShellModel.stage`, not `activeTripModel.state`
    /// separately: the `.onChange(of: activeTripModel.state)` handler above
    /// is the single place that translates trip state into `.navigating`, so
    /// this stays a one-way read of the shell's own presentation state
    /// (ADR-0028: `ActiveTripModel` is the domain truth, `MapShellModel` is
    /// the only presentation state machine).
    private var isInspectorPresented: Bool {
        switch mapShellModel.stage {
        case .browsing, .searching, .searchResults: false
        case .routePreview, .editingRoute, .stationDetail, .navigating: true
        }
    }

    private var plannedOutcome: PlanTripUseCase.Outcome? {
        guard case let .loaded(outcome) = routeComparisonModel.state else { return nil }
        return outcome
    }

    private var mapRoutes: [RouteCandidate] {
        mapShellModel.mapRoutes(planned: plannedOutcome?.routes.map(\.candidate) ?? [], trip: tripRevision?.route)
    }

    private var showsTripRoute: Bool {
        tripRevision?.route.map { mapRoutes == [$0] } ?? false
    }

    private var selectedProfileResult: PlanTripUseCase.ProfileResult? {
        guard let results = plannedOutcome?.results else { return nil }
        return results.first { $0.profile.id == routeComparisonModel.selectedProfileID } ?? results.first
    }

    private var plannedStopIDs: Set<ChargingSiteID> {
        let result = showsTripRoute ? tripRevision?.optimizerResult : selectedProfileResult?.optimizerResult
        return Set(result?.plan.map(\.station.id) ?? [])
    }

    /// Personal tariffs are the closest honest proxy for "preferred
    /// provider" available at this layer - there is no dedicated
    /// preferred-provider flag on `VehicleProfile`/`ProfileModel` yet.
    private var preferredOrganizationIDs: Set<String> {
        Set(profileModel.tariffs.map(\.organization.id))
    }
}
