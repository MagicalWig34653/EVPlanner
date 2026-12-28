import EVDomain
import Testing
@testable import EVFeatureLibrary

@MainActor
@Suite("SavedRouteRow")
struct SavedRouteRowTests {
    @Test(arguments: TripPlan.Status.allCases)
    func everyStatusHasATranslatedTitle(status: TripPlan.Status) {
        #expect(!SavedRouteRow.statusTitle(status).hasPrefix("library."))
    }
}
