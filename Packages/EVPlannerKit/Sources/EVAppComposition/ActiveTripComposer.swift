import EVApplication
import EVChargingAPIClient
import EVFeatureTrip
import EVMapKitAdapters
import EVPersistence

/// Builds a fully-wired `ActiveTripModel`.
///
/// Composition only, per `02-DEPENDENCY-RULES.md`'s composition-root rule.
/// `ActiveTripSession` is constructed once here and owned by the
/// composition root, never by a view's lifecycle (`01-MODULES.md`: "UI
/// dismissal never deallocates it"). `PersistenceStore` implements
/// `TripPlanRepository`/`ActiveTripRepository`/`TripCheckpointRepository`
/// directly, the same "one store, every port" pattern `PlanTripComposer`
/// already uses for `PersonalTariffRepository`/`CountryChargingPolicyRepository`.
@MainActor
public enum ActiveTripComposer {
    public static func makeModel(
        session: ActiveTripSession,
        persistenceStore: PersistenceStore,
        configuration: AppConfiguration = AppConfiguration()
    ) -> ActiveTripModel {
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

        return ActiveTripModel(
            session: session,
            startNavigation: StartNavigationUseCase(
                tripPlans: persistenceStore,
                transitions: persistenceStore,
                session: session
            ),
            recordCheckpoint: RecordCheckpointUseCase(
                tripPlans: persistenceStore,
                transitions: persistenceStore,
                session: session
            ),
            resumeActiveTrip: ResumeActiveTripUseCase(
                tripPlans: persistenceStore,
                activeTrips: persistenceStore,
                session: session
            ),
            replanFromCheckpoint: ReplanFromCheckpointUseCase(
                transitions: persistenceStore,
                tripPlans: persistenceStore,
                planTrip: planTrip,
                session: session
            )
        )
    }
}
