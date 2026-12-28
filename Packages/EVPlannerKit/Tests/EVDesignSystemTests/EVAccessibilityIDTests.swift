import Testing
@testable import EVDesignSystem

@Suite("Accessibility identifiers")
struct EVAccessibilityIDTests {
    @Test func everyIdentifierIsNonemptyAndGloballyUnique() {
        let rawValues = EVAccessibilityID.Planning.allCases.map(\.rawValue)
            + EVAccessibilityID.State.allCases.map(\.rawValue)
            + EVAccessibilityID.ChargingStation.allCases.map(\.rawValue)
            + EVAccessibilityID.RouteComparison.allCases.map(\.rawValue)
            + EVAccessibilityID.ActiveTrip.allCases.map(\.rawValue)
            + EVAccessibilityID.Shell.allCases.map(\.rawValue)
            + EVAccessibilityID.Profile.allCases.map(\.rawValue)
            + EVAccessibilityID.Library.allCases.map(\.rawValue)
            + EVAccessibilityID.Navigation.allCases.map(\.rawValue)

        #expect(rawValues.allSatisfy { !$0.isEmpty })
        #expect(Set(rawValues).count == rawValues.count)
    }
}
