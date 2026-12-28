import EVFeatureSettings
import EVPersistence

/// Builds a fully-wired `ProfileModel`.
///
/// Composition only, per `02-DEPENDENCY-RULES.md`'s composition-root rule.
/// `PersistenceStore` implements `VehicleProfileRepository`/
/// `PersonalTariffRepository`/`CountryChargingPolicyRepository` directly,
/// the same "one store, every port" pattern `PlanTripComposer` already uses.
@MainActor
public enum ProfileComposer {
    public static func makeModel(persistenceStore: PersistenceStore) -> ProfileModel {
        ProfileModel(
            vehicleProfiles: persistenceStore,
            personalTariffs: persistenceStore,
            chargingPolicies: persistenceStore,
            userPreferences: persistenceStore
        )
    }
}
