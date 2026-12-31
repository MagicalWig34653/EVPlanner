public enum EVAccessibilityID {
    public enum Planning: String, CaseIterable, Sendable {
        case originSearchField = "planning.originSearch.field"
        case originSearchResultsList = "planning.originSearch.results.list"
        case originSearchResultRow = "planning.originSearch.results.row"
        case destinationSearchField = "planning.destinationSearch.field"
        case searchResultsList = "planning.destinationSearch.results.list"
        case searchResultRow = "planning.destinationSearch.results.row"
        case vehiclePicker = "planning.vehicle.picker"
        case stateOfChargeSlider = "planning.stateOfCharge.slider"
        case planButton = "planning.plan.button"
        case routeMap = "planning.route.map"
        case itineraryList = "planning.itinerary.list"
        case itineraryRow = "planning.itinerary.row"
        case reachabilityBadge = "planning.reachability.badge"
        case nearbyChargingStationsButton = "planning.chargingStations.button"
        case compareRoutesButton = "planning.routeComparison.button"
    }

    public enum State: String, CaseIterable, Sendable {
        case error = "state.error.container"
        case empty = "state.empty.container"
        case loading = "state.loading.container"
    }

    public enum ChargingStation: String, CaseIterable, Sendable {
        case listContainer = "chargingStation.list.container"
        case row = "chargingStation.list.row"
        case detailContainer = "chargingStation.detail.container"
        case confidenceBadge = "chargingStation.confidence.badge"
        case sourceAttribution = "chargingStation.attribution.container"
        case sourceAttributionLink = "chargingStation.attribution.link"
        case dataAgeLabel = "chargingStation.dataAge.label"
        case addToRouteButton = "chargingStation.addToRoute.button"
        case closeButton = "chargingStation.close.button"
        case mapMarker = "chargingStation.map.marker"
        case mapCluster = "chargingStation.map.cluster"
    }

    public enum RouteComparison: String, CaseIterable, Sendable {
        case profilePicker = "routeComparison.profile.picker"
        case stopList = "routeComparison.stop.list"
        case stopRow = "routeComparison.stop.row"
        case alternatives = "routeComparison.stop.alternatives"
        case infeasibleState = "routeComparison.infeasible.container"
        case totalCost = "routeComparison.totalCost.label"
    }

    public enum ActiveTrip: String, CaseIterable, Sendable {
        case stateBadge = "activeTrip.state.badge"
        case progressContainer = "activeTrip.progress.container"
        case pauseButton = "activeTrip.pause.button"
        case resumeButton = "activeTrip.resume.button"
        case abandonButton = "activeTrip.abandon.button"
        case replanButton = "activeTrip.replan.button"
    }

    /// The map-first shell (`EVMapSheetShell`) and its always-present chrome —
    /// the map itself, the sheet container, and floating map controls.
    /// Sheet-content identifiers belong to the feature that owns that sheet
    /// (`Planning`, `ActiveTrip`, `Profile`, `Library`), not here.
    public enum Shell: String, CaseIterable, Sendable {
        case map = "shell.map"
        case sheetContainer = "shell.sheet.container"
        case searchField = "shell.search.field"
        case profileButton = "shell.profile.button"
        case backToTripButton = "shell.backToTrip.button"
        case locationButton = "shell.location.button"
        case mapModeButton = "shell.mapMode.button"
        case goButton = "shell.go.button"
        case quickAccessChip = "shell.quickAccess.chip"
        case quickAccessRow = "shell.quickAccess.row"
        case addVehicleButton = "shell.addVehicle.button"
    }

    public enum Profile: String, CaseIterable, Sendable {
        case container = "profile.container"
        case vehiclesSection = "profile.vehicles.section"
        case vehicleRow = "profile.vehicles.row"
        case vehicleAddButton = "profile.vehicles.add.button"
        case vehicleEditButton = "profile.vehicles.edit.button"
        case vehicleNameField = "profile.vehicle.form.name.field"
        case vehicleBatteryField = "profile.vehicle.form.battery.field"
        case vehicleConsumptionField = "profile.vehicle.form.consumption.field"
        case vehicleDCPowerField = "profile.vehicle.form.dcPower.field"
        case vehicleACPowerField = "profile.vehicle.form.acPower.field"
        case vehicleSaveButton = "profile.vehicle.form.save.button"
        case vehicleCancelButton = "profile.vehicle.cancelButton"
        case vehicleDiscardButton = "profile.vehicle.discardButton"
        case doneButton = "profile.done.button"
        case chargingSettingsSection = "profile.chargingSettings.section"
        case savedRoutesSection = "profile.savedRoutes.section"
        case navigationSection = "profile.navigation.section"
        case placesSection = "profile.places.section"
        case navigationScreen = "profile.navigation.screen"
        case appSettingsScreen = "profile.appSettings.screen"
        case savedPlacesScreen = "profile.savedPlaces.screen"
        case minimumSoCSlider = "profile.navigation.minimumSoC.slider"
        case optimizationPicker = "profile.navigation.optimization.picker"
        case minimumPowerPicker = "profile.navigation.minimumPower.picker"
        case avoidsTollsToggle = "profile.navigation.avoidsTolls.toggle"
        case avoidsHighwaysToggle = "profile.navigation.avoidsHighways.toggle"
        case navigationSaveButton = "profile.navigation.save.button"
        case mapStylePicker = "profile.appSettings.mapStyle.picker"
        case trafficToggle = "profile.appSettings.traffic.toggle"
        case appSettingsSaveButton = "profile.appSettings.save.button"
    }

    public enum Library: String, CaseIterable, Sendable {
        case list = "library.list"
        case row = "library.row"
        case emptyState = "library.empty.container"
    }

    public enum Navigation: String, CaseIterable, Sendable {
        case sheetContainer = "navigation.sheet.container"
        case nextStopSummary = "navigation.nextStop.summary"
        case arrivalSoC = "navigation.arrival.soc"
    }
}
