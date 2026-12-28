import EVCore
import Testing
@testable import EVDomain

@Suite("ChargingDurationEstimator")
struct ChargingDurationEstimatorTests {
    // MARK: Golden fixtures.

    @Test func goldenFixtureLowSoCWindow() {
        // 20% -> 40% is entirely inside the compact vehicle's 0-50% / 50 kW
        // segment. Station power (150 kW) exceeds the vehicle's 50 kW DC
        // limit, so the curve's 50 kW governs: 8 kWh / 50 kW = 576 s.
        let duration = ChargingDurationEstimator.duration(
            from: StateOfCharge(percentage: 20),
            to: StateOfCharge(percentage: 40),
            batteryCapacity: ReferenceVehicles.compact.usableBatteryCapacity,
            curve: ReferenceVehicles.compact.chargingCurve,
            vehicleChargeLimit: ReferenceVehicles.compact.dcChargeLimit,
            stationPowerLimit: .kilowatts(150)
        )
        #expect(duration != nil)
        #expect(abs(duration!.seconds - 576) < 1e-6)
    }

    // MARK: Edge case — taper near 80-100% is markedly slower per percent than the bottom of the curve.

    @Test func chargingTapersNear80To100Percent() {
        let lowWindow = ChargingDurationEstimator.duration(
            from: StateOfCharge(percentage: 20),
            to: StateOfCharge(percentage: 40),
            batteryCapacity: ReferenceVehicles.compact.usableBatteryCapacity,
            curve: ReferenceVehicles.compact.chargingCurve,
            vehicleChargeLimit: ReferenceVehicles.compact.dcChargeLimit,
            stationPowerLimit: .kilowatts(150)
        )
        let topWindow = ChargingDurationEstimator.duration(
            from: StateOfCharge(percentage: 80),
            to: StateOfCharge(percentage: 100),
            batteryCapacity: ReferenceVehicles.compact.usableBatteryCapacity,
            curve: ReferenceVehicles.compact.chargingCurve,
            vehicleChargeLimit: ReferenceVehicles.compact.dcChargeLimit,
            stationPowerLimit: .kilowatts(150)
        )
        #expect(lowWindow != nil)
        #expect(topWindow != nil)
        // Same 20-percentage-point span; 15 kW top-of-curve power vs 50 kW
        // bottom-of-curve power: 1920 s vs 576 s.
        #expect(abs(lowWindow!.seconds - 576) < 1e-6)
        #expect(abs(topWindow!.seconds - 1920) < 1e-6)
        #expect(topWindow!.seconds > lowWindow!.seconds)
    }

    // MARK: Explicit-failure cases — never a silently fabricated duration.

    @Test func equalSoCWindowIsZeroDuration() {
        let duration = ChargingDurationEstimator.duration(
            from: StateOfCharge(percentage: 50),
            to: StateOfCharge(percentage: 50),
            batteryCapacity: ReferenceVehicles.compact.usableBatteryCapacity,
            curve: ReferenceVehicles.compact.chargingCurve,
            vehicleChargeLimit: ReferenceVehicles.compact.dcChargeLimit,
            stationPowerLimit: .kilowatts(50)
        )
        #expect(duration == .zero)
    }

    @Test func invertedSoCWindowIsNil() {
        let duration = ChargingDurationEstimator.duration(
            from: StateOfCharge(percentage: 60),
            to: StateOfCharge(percentage: 40),
            batteryCapacity: ReferenceVehicles.compact.usableBatteryCapacity,
            curve: ReferenceVehicles.compact.chargingCurve,
            vehicleChargeLimit: ReferenceVehicles.compact.dcChargeLimit,
            stationPowerLimit: .kilowatts(50)
        )
        #expect(duration == nil)
    }

    @Test func zeroStationPowerIsNil() {
        let duration = ChargingDurationEstimator.duration(
            from: StateOfCharge(percentage: 20),
            to: StateOfCharge(percentage: 40),
            batteryCapacity: ReferenceVehicles.compact.usableBatteryCapacity,
            curve: ReferenceVehicles.compact.chargingCurve,
            vehicleChargeLimit: ReferenceVehicles.compact.dcChargeLimit,
            stationPowerLimit: .zero
        )
        #expect(duration == nil)
    }

    @Test func socOutsideCurveDomainIsNil() {
        // A curve that only covers 0-90% — requesting a window into the
        // undefined 90-100% range must fail explicitly, not silently reuse
        // the last known segment's power.
        let partialCurve = ChargingCurve(segments: [
            .init(socRange: StateOfCharge(percentage: 0)...StateOfCharge(percentage: 90), maxPower: .kilowatts(50)),
        ])
        let duration = ChargingDurationEstimator.duration(
            from: StateOfCharge(percentage: 80),
            to: StateOfCharge(percentage: 100),
            batteryCapacity: ReferenceVehicles.compact.usableBatteryCapacity,
            curve: partialCurve,
            vehicleChargeLimit: ReferenceVehicles.compact.dcChargeLimit,
            stationPowerLimit: .kilowatts(50)
        )
        #expect(duration == nil)
    }

    @Test func windowSpanningTwoCurveSegmentsIntegratesExactlyPerSegment() {
        // 40% -> 60% crosses the 0-50%/50 kW and 50-80%/30 kW boundary:
        // 10 pp at 50 kW (4 kWh / 50 kW = 288 s) + 10 pp at 30 kW
        // (4 kWh / 30 kW = 480 s) = 768 s.
        let duration = ChargingDurationEstimator.duration(
            from: StateOfCharge(percentage: 40),
            to: StateOfCharge(percentage: 60),
            batteryCapacity: ReferenceVehicles.compact.usableBatteryCapacity,
            curve: ReferenceVehicles.compact.chargingCurve,
            vehicleChargeLimit: ReferenceVehicles.compact.dcChargeLimit,
            stationPowerLimit: .kilowatts(150)
        )
        #expect(duration != nil)
        #expect(abs(duration!.seconds - 768) < 1e-6)
    }

    @Test func gapInMiddleOfCurveIsNilNotSilentlySkipped() {
        // A curve with an undefined 40-60% band. A window straddling the
        // gap must fail explicitly, not silently sum the two defined sides
        // as if they were contiguous — the exact failure mode a Codex
        // review found the previous fixed-step sampling implementation
        // could miss when the gap fell between sample points.
        let gappyCurve = ChargingCurve(segments: [
            .init(socRange: StateOfCharge(percentage: 0)...StateOfCharge(percentage: 40), maxPower: .kilowatts(50)),
            .init(socRange: StateOfCharge(percentage: 60)...StateOfCharge(percentage: 100), maxPower: .kilowatts(30)),
        ])
        let duration = ChargingDurationEstimator.duration(
            from: StateOfCharge(percentage: 30),
            to: StateOfCharge(percentage: 70),
            batteryCapacity: ReferenceVehicles.compact.usableBatteryCapacity,
            curve: gappyCurve,
            vehicleChargeLimit: ReferenceVehicles.compact.dcChargeLimit,
            stationPowerLimit: .kilowatts(150)
        )
        #expect(duration == nil)
    }

    @Test func nonPositiveBatteryCapacityIsNil() {
        let zeroCapacity = ChargingDurationEstimator.duration(
            from: StateOfCharge(percentage: 20),
            to: StateOfCharge(percentage: 40),
            batteryCapacity: .zero,
            curve: ReferenceVehicles.compact.chargingCurve,
            vehicleChargeLimit: ReferenceVehicles.compact.dcChargeLimit,
            stationPowerLimit: .kilowatts(50)
        )
        let negativeCapacity = ChargingDurationEstimator.duration(
            from: StateOfCharge(percentage: 20),
            to: StateOfCharge(percentage: 40),
            batteryCapacity: Energy(wattHours: -1000),
            curve: ReferenceVehicles.compact.chargingCurve,
            vehicleChargeLimit: ReferenceVehicles.compact.dcChargeLimit,
            stationPowerLimit: .kilowatts(50)
        )
        #expect(zeroCapacity == nil)
        #expect(negativeCapacity == nil)
    }

    // MARK: Property-based test.

    @Test func durationIsMonotonicallyNonIncreasingInStationPower() {
        var rng = SeededRandomNumberGenerator(seed: 4)
        for _ in 0..<200 {
            let vehicle = Bool.random(using: &rng) ? ReferenceVehicles.compact : ReferenceVehicles.flagship
            let arrival = StateOfCharge(percentage: rng.double(in: 0...95))
            let departure = StateOfCharge(percentage: arrival.percentage + rng.double(in: 0.5...5))
            let lowerPower = Power.kilowatts(rng.double(in: 1...100))
            let higherPower = lowerPower + Power.kilowatts(rng.double(in: 0...200))

            guard
                let durationAtLowerPower = ChargingDurationEstimator.duration(
                    from: arrival, to: departure, batteryCapacity: vehicle.usableBatteryCapacity,
                    curve: vehicle.chargingCurve, vehicleChargeLimit: vehicle.dcChargeLimit, stationPowerLimit: lowerPower
                ),
                let durationAtHigherPower = ChargingDurationEstimator.duration(
                    from: arrival, to: departure, batteryCapacity: vehicle.usableBatteryCapacity,
                    curve: vehicle.chargingCurve, vehicleChargeLimit: vehicle.dcChargeLimit, stationPowerLimit: higherPower
                )
            else { continue }

            #expect(durationAtHigherPower.seconds <= durationAtLowerPower.seconds + 1e-6)
        }
    }
}
