import Testing
import EVAppComposition

/// Wiring-only smoke test (ADR-0017): confirms the composition root actually
/// resolves - `PersistenceContainerFactory`, `PersistenceStore`, both MapKit
/// adapters, and every planning use case - end to end. No business-logic
/// assertions belong here.
@Suite("App composition")
struct EVPlannerTests {
    @Test @MainActor func appRootViewComposesWithoutCrashing() {
        _ = AppRootView()
    }
}
