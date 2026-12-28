import EVApplication
import EVCore
import EVDomain
import Testing
@testable import EVFeaturePlanning

@Suite("DestinationPlanning")
@MainActor
struct DestinationPlanningTests {
    @Test func oneDestinationChoiceAsksForRoutesExactlyOnce() async {
        let vehicle = ReferenceVehicleCatalog.defaultProfile(id: VehicleProfileID())
        let directions = FakeDirectionsPort(result: .success([]))
        let repository = FakeVehicleProfileRepository(profiles: [vehicle])
        let planning = PlanningCanvasModel(
            searchPlaces: SearchPlacesUseCase(placeSearch: FakePlaceSearchPort(result: .success([]))),
            vehicleProfiles: repository
        )
        let comparison = RouteComparisonModel(planTrip: PlanTripUseCase(
            directions: directions,
            vehicleProfiles: repository,
            corridorCandidates: FindChargingStopCandidatesInCorridorUseCase(
                stationPort: NoStations(),
                reverseGeocoding: NoCountry()
            ),
            personalTariffs: NoTariffs(),
            countryChargingPolicies: NoPolicies()
        ))
        await planning.onAppear()
        planning.selectedOrigin = PlaceSuggestion(name: "Berlin", coordinate: Coordinate(latitude: 52.5, longitude: 13.4))
        planning.selectedDestination = PlaceSuggestion(name: "Munich", coordinate: Coordinate(latitude: 48.1, longitude: 11.6))

        DestinationPlanning.start(planning: planning, comparison: comparison, preferences: NavigationPreferences())
        for _ in 0..<1_000 where comparison.state == .planning { await Task.yield() }

        #expect(await directions.calls.count == 1)
    }
}

private struct NoStations: ChargingStationPort {
    func stations(inCorridor corridor: RouteCorridor, connectors: [ConnectorType]) async throws -> [ChargingStation] { [] }
    func stations(nearby coordinate: Coordinate, radius: Distance, connectors: [ConnectorType]) async throws -> [ChargingStation] { [] }
    func station(id upstreamID: String) async throws -> ChargingStation? { nil }
}

private struct NoCountry: ReverseGeocodingPort {
    func countryCode(at coordinate: Coordinate) async throws -> ISOCountryCode? { nil }
}

private struct NoTariffs: PersonalTariffRepository {
    func save(_ tariff: PersonalTariff) async throws {}
    func fetch(id: PersonalTariffID) async throws -> PersonalTariff? { nil }
    func fetchAll() async throws -> [PersonalTariff] { [] }
    func delete(id: PersonalTariffID) async throws {}
}

private struct NoPolicies: CountryChargingPolicyRepository {
    func save(_ policy: CountryChargingPolicy) async throws {}
    func fetch(id: CountryChargingPolicyID) async throws -> CountryChargingPolicy? { nil }
    func fetchAll() async throws -> [CountryChargingPolicy] { [] }
    func delete(id: CountryChargingPolicyID) async throws {}
}
