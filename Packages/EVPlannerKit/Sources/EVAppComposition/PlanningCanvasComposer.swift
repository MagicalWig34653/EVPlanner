import EVApplication
import EVFeaturePlanning
import EVMapKitAdapters
import EVPersistence

/// Builds a fully-wired `PlanningCanvasModel` for the planning canvas.
///
/// Composition only, per `02-DEPENDENCY-RULES.md`'s composition-root rule —
/// no business logic lives here. Slice 5 deliberately does not construct
/// `GoingElectricClient`: that needs `SecretProviding`, and the Info.plist
/// secret-injection gap (`docs/adr/0021`) is resolved in Slice 6, the first
/// slice that actually wires the client behind a running screen.
@MainActor
public enum PlanningCanvasComposer {
    public static func makeModel(persistenceStore: PersistenceStore) -> PlanningCanvasModel {
        let placeSearch = MKLocalSearchPlaceSearchAdapter()

        return PlanningCanvasModel(
            searchPlaces: SearchPlacesUseCase(placeSearch: placeSearch),
            vehicleProfiles: persistenceStore
        )
    }
}
