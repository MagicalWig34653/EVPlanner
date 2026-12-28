import EVApplication
import EVFeatureLibrary
import EVPersistence

/// Builds a fully-wired `SavedRoutesModel`.
///
/// Composition only, per `02-DEPENDENCY-RULES.md`'s composition-root rule.
/// Shares the composition root's single `ActiveTripSession` with
/// `ActiveTripComposer` so starting navigation from the saved-routes list
/// updates the same session every scene observes (`01-MODULES.md`), rather
/// than a second, disconnected `StartNavigationUseCase` instance.
/// `StartNavigationUseCase` itself needs no `PlanTripUseCase` — unlike
/// `ReplanFromCheckpointUseCase`, it only reads an already-frozen revision.
@MainActor
public enum SavedRoutesComposer {
    public static func makeModel(
        session: ActiveTripSession,
        persistenceStore: PersistenceStore
    ) -> SavedRoutesModel {
        SavedRoutesModel(
            repository: persistenceStore,
            startNavigation: StartNavigationUseCase(
                tripPlans: persistenceStore,
                transitions: persistenceStore,
                session: session
            )
        )
    }
}
