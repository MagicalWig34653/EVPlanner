import Testing
@testable import EVCore

@Suite("Unit conversions")
struct UnitConversionTests {
    @Test func distanceKilometersRoundtrips() {
        let d = Distance.kilometers(12.5)
        #expect(d.meters == 12500)
        #expect(d.kilometers == 12.5)
    }

    @Test func distanceArithmetic() {
        let sum = Distance.kilometers(1) + Distance.kilometers(2)
        #expect(sum == Distance.kilometers(3))
        #expect(Distance.zero == Distance.meters(0))
    }

    @Test func energyKilowattHoursRoundtrips() {
        let e = Energy.kilowattHours(40)
        #expect(e.wattHours == 40000)
        #expect(e.kilowattHours == 40)
    }

    @Test func energyDivisionGivesRatio() {
        let ratio = Energy.kilowattHours(20) / Energy.kilowattHours(40)
        #expect(abs(ratio - 0.5) < 1e-9)
    }

    @Test func powerKilowattsRoundtrips() {
        let p = Power.kilowatts(50)
        #expect(p.watts == 50000)
        #expect(p.kilowatts == 50)
    }

    @Test func powerEnergyOverDuration() {
        let energy = Power.kilowatts(10).energy(over: .seconds(3600))
        #expect(abs(energy.kilowattHours - 10) < 1e-9)
    }

    @Test func speedKilometersPerHourRoundtrips() {
        let s = Speed.kilometersPerHour(90)
        #expect(abs(s.metersPerSecond - 25) < 1e-9)
        #expect(abs(s.kilometersPerHour - 90) < 1e-9)
    }

    @Test func speedDurationToCoverDistance() {
        let duration = Speed.kilometersPerHour(60).duration(toCover: .kilometers(30))
        #expect(duration != nil)
        #expect(abs(duration!.seconds - 1800) < 1e-6)
    }

    @Test func zeroSpeedCannotCoverDistance() {
        #expect(Speed.zero.duration(toCover: .kilometers(1)) == nil)
    }

    @Test func temperatureFahrenheitRoundtrips() {
        let t = Temperature.fahrenheit(32)
        #expect(abs(t.celsius - 0) < 1e-9)
    }

    @Test func stateOfChargeFromEnergy() {
        let soc = StateOfCharge.fraction(of: .kilowattHours(20), ofCapacity: .kilowattHours(40))
        #expect(abs(soc.percentage - 50) < 1e-9)
    }

    @Test func stateOfChargeFromEnergyWithZeroCapacityIsExplicitZero() {
        let soc = StateOfCharge.fraction(of: .kilowattHours(20), ofCapacity: .zero)
        #expect(soc == .zero)
    }

    @Test func energyCorrespondingToStateOfCharge() {
        let energy = Energy.corresponding(to: StateOfCharge(percentage: 25), ofCapacity: .kilowattHours(40))
        #expect(abs(energy.kilowattHours - 10) < 1e-9)
    }

    @Test func energyRateTimesDistance() {
        let energy = EnergyRate(wattHoursPerKilometer: 150) * Distance.kilometers(10)
        #expect(abs(energy.wattHours - 1500) < 1e-9)
    }
}
