import Foundation
import EVCore
import EVDomain
import EVApplication

/// Deterministic fixture data shared by this module's `#Preview`s — mirrors
/// the fixture-building style the now-deleted `PlanningCanvasPreviews.swift`/
/// `RouteComparisonPreviews.swift` used, kept as one file so previews don't
/// each re-derive the same domain values.
enum PlanningFixtures {
    static let berlin = Coordinate(latitude: 52.52, longitude: 13.405)
    static let hamburg = Coordinate(latitude: 53.5511, longitude: 9.9937)

    static let originSuggestion = PlaceSuggestion(name: "Berlin", subtitle: "Germany", coordinate: berlin)
    static let destinationSuggestion = PlaceSuggestion(name: "Hamburg", subtitle: "Germany", coordinate: hamburg)

    static let searchResults: [PlaceSuggestion] = [
        PlaceSuggestion(name: "Hamburg", subtitle: "Germany", coordinate: hamburg),
        PlaceSuggestion(name: "Hamburg Airport", subtitle: "Flughafenstraße, Hamburg", coordinate: Coordinate(latitude: 53.6304, longitude: 9.9882)),
        PlaceSuggestion(name: "Hamburg Hauptbahnhof", subtitle: "Hachmannplatz, Hamburg", coordinate: Coordinate(latitude: 53.5528, longitude: 10.0067)),
    ]

    static let vehicle = VehicleProfile(
        id: VehicleProfileID(),
        name: "Model 3 Long Range",
        usableBatteryCapacity: .kilowattHours(75),
        connectors: [ConnectorCapability(connectorType: .ccs, maxPower: .kilowatts(250))],
        acChargeLimit: .kilowatts(11),
        dcChargeLimit: .kilowatts(250),
        chargingCurve: ChargingCurve(segments: [
            .init(socRange: StateOfCharge(percentage: 0)...StateOfCharge(percentage: 100), maxPower: .kilowatts(200)),
        ]),
        energyModel: EnergyModel(
            consumptionBySpeed: [
                SpeedConsumptionPoint(speed: .kilometersPerHour(100), consumptionRate: EnergyRate(wattHoursPerKilometer: 160)),
            ],
            temperatureModifier: TemperatureModifierCurve(points: [
                .init(temperature: .init(celsius: 20), multiplier: 1.0),
            ]),
            auxiliaryLoad: .kilowatts(0.8),
            elevationEnergyPerMeterRise: Energy(wattHours: 2.0),
            regenerativeBrakingLimit: .kilowatts(60)
        ),
        defaultReserve: StateOfCharge(percentage: 10)
    )

    static let routeRequest = RouteRequest(
        origin: Waypoint(coordinate: berlin, name: "Berlin"),
        destination: Waypoint(coordinate: hamburg, name: "Hamburg"),
        departureDate: Date(timeIntervalSince1970: 1_800_000_000),
        vehicleProfileID: vehicle.id
    )

    static let routeCandidate = RouteCandidate(
        polyline: Polyline(coordinates: [berlin, Coordinate(latitude: 52.9, longitude: 11.6), hamburg]),
        segments: [
            RouteSegment(polyline: Polyline(coordinates: [berlin, hamburg]), distance: .kilometers(289), expectedSpeed: .kilometersPerHour(110)),
        ],
        expectedTravelTime: .seconds(9_600),
        trafficAware: false
    )

    static let alternativeRouteCandidate = RouteCandidate(
        polyline: Polyline(coordinates: [berlin, Coordinate(latitude: 52.6, longitude: 12.9), hamburg]),
        segments: [
            RouteSegment(polyline: Polyline(coordinates: [berlin, hamburg]), distance: .kilometers(305), expectedSpeed: .kilometersPerHour(100)),
        ],
        expectedTravelTime: .seconds(10_400),
        trafficAware: false
    )

    static let reachabilityEnvelope = ReachabilityEnvelope(
        maxReachableDistance: .kilometers(280),
        socAtMaxReachableDistance: StateOfCharge(percentage: 10),
        outcome: .allSegmentsReachable
    )

    static func previewRow(candidate: RouteCandidate) -> RouteEnergyPreviewRow {
        RouteEnergyPreviewRow(candidate: candidate, envelope: reachabilityEnvelope)
    }

    static let previewRows: [RouteEnergyPreviewRow] = [previewRow(candidate: routeCandidate), previewRow(candidate: alternativeRouteCandidate)]

    static func station(name: String = "Voltpark Hamburg", upstreamID: String = "ge-1", confidence: DataConfidence = .verified) -> ChargingStation {
        let source = ChargingDataObservation.SourceID(raw: "goingelectric")
        return ChargingStation(
            id: ChargingSiteID(),
            coordinate: Coordinate(latitude: 52.9, longitude: 11.6),
            operatorIdentity: OrganizationIdentity(id: "voltpark", displayName: name, role: .chargePointOperator),
            connectors: [ConnectorCapability(connectorType: .ccs, maxPower: .kilowatts(350))],
            accessRestriction: .publicAccess,
            observations: [
                .init(source: source, upstreamStationID: upstreamID, fetchedAt: Date(timeIntervalSince1970: 1_800_000_000), freshness: .fresh, detailURL: URL(string: "https://www.goingelectric.de/stromtankstellen/")),
            ],
            identity: ChargingSiteIdentity(confidence: confidence, mergedFrom: [source])
        )
    }

    static func disclosedStation(name: String = "Voltpark Hamburg", confidence: DataConfidence = .verified) throws -> DisclosedChargingStation {
        try DisclosedChargingStation(
            station: station(name: name, confidence: confidence),
            fetchedAt: Date(timeIntervalSince1970: 1_800_000_000),
            asOf: Date(timeIntervalSince1970: 1_800_000_000)
        )
    }

    static let disclosedStations: [DisclosedChargingStation] = [
        try! disclosedStation(name: "Voltpark Hamburg", confidence: .verified),
        try! disclosedStation(name: "Amperia Musterfeld", confidence: .singleSource),
        try! disclosedStation(name: "Unbenannt", confidence: .uncertain),
    ]

    static func chargingStopPlan(station: ChargingStation) -> ChargingStopPlan {
        ChargingStopPlan(
            id: ChargingStopID(),
            station: station,
            arrivalSoC: StateOfCharge(percentage: 12),
            departureSoC: StateOfCharge(percentage: 80),
            estimatedDuration: .seconds(1_500),
            effectivePrice: EffectivePrice(
                amount: Money(minorUnits: 4_500, currency: CurrencyCode(raw: "EUR")),
                range: nil,
                source: .providerObservation,
                confidence: .verified,
                explanation: PlanExplanation.Fact(stage: .chargingDuration, statement: "Selected for lowest detour on this leg.")
            ),
            reasonSelected: PlanExplanation.Fact(stage: .chargingDuration, statement: "Lowest detour on this leg."),
            alternatives: []
        )
    }

    static let optimizerResult = StopOptimizer.Result(
        plan: [chargingStopPlan(station: station())],
        infeasible: false,
        facts: []
    )

    static let tripCost = TripCostCalculator.TripCost(
        total: Money(minorUnits: 4_500, currency: CurrencyCode(raw: "EUR")),
        range: nil,
        perStop: [:],
        currencyConflict: false,
        facts: []
    )

    static let profileResult = PlanTripUseCase.ProfileResult(
        profile: .fastest,
        route: routeCandidate,
        optimizerResult: optimizerResult,
        explanation: PlanExplanation(facts: []),
        tripCost: tripCost
    )

    static let plannedTripPlan = TripPlan(
        id: TripPlanID(),
        status: .planned,
        isFavorite: false,
        headRevisionID: TripPlanRevisionID(),
        vehicleProfileID: vehicle.id,
        createdAt: Date(timeIntervalSince1970: 1_800_000_000),
        updatedAt: Date(timeIntervalSince1970: 1_800_000_000)
    )

    /// Builds a `PlanningCanvasModel` via its internal preview initializer — the ports below are never actually
    /// invoked by a static `#Preview`, so they only need to satisfy the
    /// initializer's types, not do anything real.
    @MainActor
    static func planningCanvasModel(
        selectedOrigin: PlaceSuggestion? = nil,
        selectedDestination: PlaceSuggestion? = nil
    ) -> PlanningCanvasModel {
        PlanningCanvasModel(
            searchPlaces: SearchPlacesUseCase(placeSearch: PreviewPlaceSearchPort()),
            vehicleProfiles: PreviewVehicleProfileRepository(),
            previewVehicleProfiles: [vehicle],
            selectedOrigin: selectedOrigin,
            selectedDestination: selectedDestination,
            selectedVehicleID: vehicle.id
        )
    }
}

private struct PreviewPlaceSearchPort: PlaceSearchPort {
    func search(query: String, near: Coordinate?, limit: Int) async throws -> [PlaceSuggestion] {
        PlanningFixtures.searchResults
    }
}

private struct PreviewVehicleProfileRepository: VehicleProfileRepository {
    func save(_ profile: VehicleProfile) async throws {}
    func fetch(id: VehicleProfileID) async throws -> VehicleProfile? { PlanningFixtures.vehicle }
    func fetchAll() async throws -> [VehicleProfile] { [PlanningFixtures.vehicle] }
    func delete(id: VehicleProfileID) async throws {}
}
