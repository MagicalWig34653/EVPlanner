import EVCore
import Testing
@testable import EVDomain

@Suite("SegmentEnergyEstimator")
struct SegmentEnergyEstimatorTests {
    // MARK: Golden fixtures — hand-computed, exact at curve reference points.

    @Test func goldenFixtureCompactNoElevation() {
        let segment = DrivingSegment(
            distance: .kilometers(100),
            expectedSpeed: .kilometersPerHour(50),
            elevationDelta: nil,
            ambientTemperature: .init(celsius: 20)
        )
        let estimate = SegmentEnergyEstimator.estimate(segment, vehicle: ReferenceVehicles.compact)

        #expect(abs(estimate.consumed.wattHours - 13600) < 1e-6)
        #expect(estimate.recuperated == .zero)
        #expect(estimate.confidenceNote == "no elevation data")
    }

    @Test func goldenFixtureFlagshipNoElevation() {
        let segment = DrivingSegment(
            distance: .kilometers(100),
            expectedSpeed: .kilometersPerHour(50),
            elevationDelta: nil,
            ambientTemperature: .init(celsius: 20)
        )
        let estimate = SegmentEnergyEstimator.estimate(segment, vehicle: ReferenceVehicles.flagship)

        #expect(abs(estimate.consumed.wattHours - 16000) < 1e-6)
        #expect(estimate.recuperated == .zero)
        #expect(estimate.confidenceNote == "no elevation data")
    }

    @Test func goldenFixtureUphillConsumption() {
        let segment = DrivingSegment(
            distance: .kilometers(5),
            expectedSpeed: .kilometersPerHour(50),
            elevationDelta: .meters(500),
            ambientTemperature: .init(celsius: 20)
        )
        let estimate = SegmentEnergyEstimator.estimate(segment, vehicle: ReferenceVehicles.compact)

        #expect(abs(estimate.consumed.wattHours - 1680) < 1e-6)
        #expect(estimate.recuperated == .zero)
        #expect(estimate.confidenceNote == nil)
    }

    // MARK: Edge case — recuperation capped at the regen limit regardless of grade steepness.

    @Test func recuperationCappedAtRegenLimitOnSteepDescent() {
        let segment = DrivingSegment(
            distance: .kilometers(1),
            expectedSpeed: .kilometersPerHour(50),
            elevationDelta: .meters(-1000),
            ambientTemperature: .init(celsius: 20)
        )
        let estimate = SegmentEnergyEstimator.estimate(segment, vehicle: ReferenceVehicles.compact)

        // Raw recuperation would be 2 Wh/m * 1000 m = 2000 Wh, but the
        // vehicle's 30 kW regen limit over the ~72 s segment caps it at 600 Wh.
        #expect(abs(estimate.consumed.wattHours - 136) < 1e-6)
        #expect(abs(estimate.recuperated.wattHours - 600) < 1e-6)
        #expect(estimate.confidenceNote == nil)
    }

    // MARK: Edge case — temperature extremes.

    @Test func temperatureExtremesOrderConsumptionCorrectly() {
        func consumed(atCelsius celsius: Double) -> Double {
            let segment = DrivingSegment(
                distance: .kilometers(10),
                expectedSpeed: .kilometersPerHour(50),
                elevationDelta: nil,
                ambientTemperature: .init(celsius: celsius)
            )
            return SegmentEnergyEstimator.estimate(segment, vehicle: ReferenceVehicles.compact).consumed.wattHours
        }

        let cold = consumed(atCelsius: -10)
        let neutral = consumed(atCelsius: 20)
        let hot = consumed(atCelsius: 35)

        #expect(abs(cold - 1720) < 1e-6)
        #expect(abs(neutral - 1360) < 1e-6)
        #expect(abs(hot - 1420) < 1e-6)
        #expect(cold > hot)
        #expect(hot > neutral)
    }

    @Test func noAmbientTemperatureIsNeutral() {
        let withNoReading = DrivingSegment(distance: .kilometers(10), expectedSpeed: .kilometersPerHour(50))
        let atReferencePoint = DrivingSegment(
            distance: .kilometers(10),
            expectedSpeed: .kilometersPerHour(50),
            ambientTemperature: .init(celsius: 20)
        )
        let a = SegmentEnergyEstimator.estimate(withNoReading, vehicle: ReferenceVehicles.compact)
        let b = SegmentEnergyEstimator.estimate(atReferencePoint, vehicle: ReferenceVehicles.compact)
        #expect(abs(a.consumed.wattHours - b.consumed.wattHours) < 1e-6)
    }

    @Test func confidenceNoteComposesIndependentlyForEachMissingInput() {
        // Regression test for a confirmed pre-existing bug: a non-nil
        // elevationDelta unconditionally cleared confidenceNote, silently
        // discarding the fact that ambientTemperature was also missing.
        let bothMissing = DrivingSegment(distance: .kilometers(10), expectedSpeed: .kilometersPerHour(50))
        let onlyElevationMissing = DrivingSegment(distance: .kilometers(10), expectedSpeed: .kilometersPerHour(50), ambientTemperature: .init(celsius: 20))
        let onlyTemperatureMissing = DrivingSegment(distance: .kilometers(10), expectedSpeed: .kilometersPerHour(50), elevationDelta: .meters(10))
        let neitherMissing = DrivingSegment(distance: .kilometers(10), expectedSpeed: .kilometersPerHour(50), elevationDelta: .meters(10), ambientTemperature: .init(celsius: 20))

        #expect(SegmentEnergyEstimator.estimate(bothMissing, vehicle: ReferenceVehicles.compact).confidenceNote == "no elevation data; no ambient temperature data")
        #expect(SegmentEnergyEstimator.estimate(onlyElevationMissing, vehicle: ReferenceVehicles.compact).confidenceNote == "no elevation data")
        #expect(SegmentEnergyEstimator.estimate(onlyTemperatureMissing, vehicle: ReferenceVehicles.compact).confidenceNote == "no ambient temperature data")
        #expect(SegmentEnergyEstimator.estimate(neitherMissing, vehicle: ReferenceVehicles.compact).confidenceNote == nil)
    }

    // MARK: Property-based tests.

    @Test func consumptionIsMonotonicNonDecreasingInDistance() {
        var rng = SeededRandomNumberGenerator(seed: 1)
        for _ in 0..<200 {
            let speed = Speed.kilometersPerHour(rng.double(in: 10...160))
            let d1 = Distance.kilometers(rng.double(in: 0...500))
            let d2 = d1 + Distance.kilometers(rng.double(in: 0...500))
            let vehicle = Bool.random(using: &rng) ? ReferenceVehicles.compact : ReferenceVehicles.flagship

            let e1 = SegmentEnergyEstimator.estimate(DrivingSegment(distance: d1, expectedSpeed: speed), vehicle: vehicle)
            let e2 = SegmentEnergyEstimator.estimate(DrivingSegment(distance: d2, expectedSpeed: speed), vehicle: vehicle)

            #expect(e2.consumed.wattHours >= e1.consumed.wattHours - 1e-9)
        }
    }

    @Test func recuperationNeverExceedsRegenLimitOverSegmentDuration() {
        var rng = SeededRandomNumberGenerator(seed: 2)
        for _ in 0..<200 {
            let vehicle = Bool.random(using: &rng) ? ReferenceVehicles.compact : ReferenceVehicles.flagship
            let speed = Speed.kilometersPerHour(rng.double(in: 5...160))
            let distance = Distance.kilometers(rng.double(in: 0.1...50))
            let drop = Distance.meters(-rng.double(in: 0...200_000))
            let segment = DrivingSegment(distance: distance, expectedSpeed: speed, elevationDelta: drop)

            let estimate = SegmentEnergyEstimator.estimate(segment, vehicle: vehicle)
            let duration = speed.duration(toCover: distance) ?? .zero
            let cap = vehicle.energyModel.regenerativeBrakingLimit.energy(over: duration)

            #expect(estimate.recuperated.wattHours <= cap.wattHours + 1e-6)
            #expect(estimate.recuperated.wattHours >= -1e-9)
            #expect(estimate.consumed.wattHours >= -1e-9)
        }
    }
}
