import EVApplication
import EVChargingAPIClient
import EVFeaturePlanning
import EVMapKitAdapters
import EVPersistence

/// Builds a fully-wired `RouteComparisonModel`.
///
/// Composition only, per `02-DEPENDENCY-RULES.md`'s composition-root rule.
/// Mirrors `ChargingStationsComposer`'s pattern for constructing
/// `GoingElectricClient` behind `AppConfiguration`'s `SecretProviding`/
/// `ClockProviding`.
/// `PersistenceStore` also implements `PersonalTariffRepository`/
/// `CountryChargingPolicyRepository` directly, the same "one store, every
/// port" pattern already used for `VehicleProfileRepository`.
@MainActor
public enum PlanTripComposer {
    public static func makeModel(
        persistenceStore: PersistenceStore,
        configuration: AppConfiguration = AppConfiguration()
    ) -> RouteComparisonModel {
        let directions = MapKitDirectionsAdapter()
        let stationPort = GoingElectricClient(secrets: configuration.secrets, clock: configuration.clock)
        let reverseGeocoding = MKReverseGeocodingAdapter()
        let corridorCandidates = FindChargingStopCandidatesInCorridorUseCase(
            stationPort: stationPort,
            reverseGeocoding: reverseGeocoding
        )
        let planTrip = PlanTripUseCase(
            directions: directions,
            vehicleProfiles: persistenceStore,
            corridorCandidates: corridorCandidates,
            personalTariffs: persistenceStore,
            countryChargingPolicies: persistenceStore
        )
        return RouteComparisonModel(planTrip: planTrip)
    }
}
