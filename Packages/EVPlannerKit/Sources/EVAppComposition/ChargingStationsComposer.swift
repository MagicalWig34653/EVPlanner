import EVApplication
import EVChargingAPIClient
import EVFeaturePlanning
import EVPersistence

/// Builds a fully-wired `ChargingStationsModel`.
///
/// Composition only, per `02-DEPENDENCY-RULES.md`'s composition-root rule.
/// `FindNearbyChargingStationsUseCase` needs `ChargingStationCachePort`
/// directly (for each cached entry's real `fetchedAt`, which age disclosure
/// depends on) rather than `GoingElectricCache` — `GoingElectricCache.fetch`
/// discards that timestamp, so `PersistenceStore`'s own
/// `ChargingStationCachePort` conformance is passed straight through
/// instead. `GoingElectricCache` remains correct, tested utility code
/// (`EVChargingAPIClientTests`) that a future consumer with simpler needs
/// can still use; it is not dead code, just not this one's dependency.
@MainActor
public enum ChargingStationsComposer {
    public static func makeModel(
        persistenceStore: PersistenceStore,
        configuration: AppConfiguration = AppConfiguration()
    ) -> ChargingStationsModel {
        let client = GoingElectricClient(secrets: configuration.secrets, clock: configuration.clock)
        let useCase = FindNearbyChargingStationsUseCase(
            stationPort: client,
            cache: persistenceStore,
            clock: configuration.clock
        )
        return ChargingStationsModel(
            findNearbyStations: useCase,
            resolveStationPrices: ResolveStationPricesUseCase(personalTariffs: persistenceStore)
        )
    }
}
