import EVCore
import Testing
@testable import EVDomain

@Suite("ChargingCurve")
struct ChargingCurveTests {
    @Test func returnsPowerForSegmentContainingSoC() {
        let power = ReferenceVehicles.compact.chargingCurve.maxPower(at: StateOfCharge(percentage: 65))
        #expect(power == .kilowatts(30))
    }

    @Test func returnsNilOutsideEverySegment() {
        let partialCurve = ChargingCurve(segments: [
            .init(socRange: StateOfCharge(percentage: 0)...StateOfCharge(percentage: 90), maxPower: .kilowatts(50)),
        ])
        #expect(partialCurve.maxPower(at: StateOfCharge(percentage: 95)) == nil)
    }

    @Test func boundaryValuesResolveToTheContainingSegment() {
        let curve = ReferenceVehicles.compact.chargingCurve
        #expect(curve.maxPower(at: StateOfCharge(percentage: 0)) == .kilowatts(50))
        #expect(curve.maxPower(at: StateOfCharge(percentage: 100)) == .kilowatts(15))
    }
}
