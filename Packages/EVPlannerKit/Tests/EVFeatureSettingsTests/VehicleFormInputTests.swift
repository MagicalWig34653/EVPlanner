import Testing
import EVCore
import EVDomain
@testable import EVFeatureSettings

@MainActor
struct VehicleFormInputTests {
    @Test(arguments: ["3.7", "3,7", " 3,7 "])
    func eitherDecimalSeparatorMeansTheSameNumber(text: String) {
        #expect(VehicleFormView.number(text) == 3.7)
    }

    @Test func powerOfAMissingPlugKindIsNotPrefilled() {
        let dcOnly = VehicleSpecification(name: "A", usableBatteryCapacity: .kilowattHours(50), consumption: EnergyRate(wattHoursPerKilometer: 170), dcChargeLimit: .kilowatts(170), acChargeLimit: .kilowatts(170), connectors: [.ccs])
        #expect(VehicleFormView.dcLimit(prefilledFrom: dcOnly) == 170)
        #expect(VehicleFormView.acLimit(prefilledFrom: dcOnly) == 11)
        var acOnly = dcOnly
        acOnly.connectors = [.type2]
        #expect(VehicleFormView.dcLimit(prefilledFrom: acOnly) == nil)
        #expect(VehicleFormView.acLimit(prefilledFrom: nil) == 11)
    }
}
