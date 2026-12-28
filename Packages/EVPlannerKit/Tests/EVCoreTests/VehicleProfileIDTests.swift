import Foundation
import Testing
@testable import EVCore

@Suite("VehicleProfileID equality")
struct VehicleProfileIDTests {
    @Test func sameRawValueIsEqual() {
        let uuid = UUID()
        #expect(VehicleProfileID(rawValue: uuid) == VehicleProfileID(rawValue: uuid))
    }

    @Test func generatedIDsAreDistinct() {
        #expect(VehicleProfileID() != VehicleProfileID())
    }

    @Test func isHashable() {
        var set = Set<VehicleProfileID>()
        let id = VehicleProfileID()
        set.insert(id)
        set.insert(id)
        #expect(set.count == 1)
    }
}
