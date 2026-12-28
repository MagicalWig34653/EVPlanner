import EVCore
import Testing
@testable import EVDomain

@Suite("VehicleSpecification")
struct VehicleSpecificationTests {
    private func specification(connectors: Set<ConnectorType> = [.ccs, .type2]) -> VehicleSpecification {
        VehicleSpecification(
            name: "My car",
            usableBatteryCapacity: .kilowattHours(77),
            consumption: EnergyRate(wattHoursPerKilometer: 180),
            dcChargeLimit: .kilowatts(170),
            acChargeLimit: .kilowatts(22),
            connectors: connectors
        )
    }

    @Test func profileUsesTheEnteredBatteryPowerAndConnectors() {
        let id = VehicleProfileID()
        let profile = VehicleProfile(id: id, specification: specification())

        #expect(profile.id == id)
        #expect(profile.name == "My car")
        #expect(profile.usableBatteryCapacity == .kilowattHours(77))
        #expect(profile.dcChargeLimit == .kilowatts(170))
        #expect(profile.acChargeLimit == .kilowatts(22))
        #expect(profile.chargingCurve.maxPower(at: StateOfCharge(percentage: 20)) == .kilowatts(170))
        #expect(profile.connectors == [
            ConnectorCapability(connectorType: .ccs, maxPower: .kilowatts(170)),
            ConnectorCapability(connectorType: .type2, maxPower: .kilowatts(22)),
        ])
    }

    @Test func enteredConsumptionIsWhatHundredKilometersAtCountryRoadSpeedCost() {
        let profile = VehicleProfile(id: VehicleProfileID(), specification: specification())
        let segment = DrivingSegment(distance: .kilometers(100), expectedSpeed: .kilometersPerHour(90))

        let estimate = SegmentEnergyEstimator.estimate(segment, vehicle: profile)

        #expect(abs(estimate.consumed.kilowattHours - 18) < 0.001)
    }

    @Test func aCarWithoutFastChargingPlugChargesAtItsACLimit() {
        let profile = VehicleProfile(id: VehicleProfileID(), specification: specification(connectors: [.type2]))

        #expect(profile.dcChargeLimit == .kilowatts(22))
        #expect(profile.chargingCurve.maxPower(at: StateOfCharge(percentage: 20)) == .kilowatts(22))
    }

    @Test func specificationRoundTripsThroughTheProfile() {
        let restored = VehicleProfile(id: VehicleProfileID(), specification: specification()).specification

        #expect(restored.name == "My car")
        #expect(restored.connectors == [.ccs, .type2])
        #expect(abs(restored.consumption.wattHoursPerKilometer - 180) < 0.001)
        #expect(restored.dcChargeLimit == .kilowatts(170))
        #expect(restored.acChargeLimit == .kilowatts(22))
    }

    @Test func implausibleValuesAreInvalid() {
        #expect(specification().isValid)
        var blank = specification(); blank.name = "  "
        var battery = specification(); battery.usableBatteryCapacity = .kilowattHours(0)
        var consumption = specification(); consumption.consumption = EnergyRate(wattHoursPerKilometer: 2000)
        var power = specification(); power.dcChargeLimit = .kilowatts(0)
        var plugs = specification(); plugs.connectors = []
        for invalid in [blank, battery, consumption, power, plugs] {
            #expect(!invalid.isValid)
        }
    }
}
