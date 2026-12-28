import EVCore
import Testing
@testable import EVDomain

@Suite("ReachabilityEnvelopeCalculator")
struct ReachabilityEnvelopeCalculatorTests {
    // MARK: Edge case — 0% / at-or-below-reserve starting SoC.

    @Test func startingAtReserveIsAlreadyAtOrBelowReserve() {
        let reserve = StateOfCharge(percentage: 10)
        let envelope = ReachabilityEnvelopeCalculator.envelope(
            for: [DrivingSegment(distance: .kilometers(100), expectedSpeed: .kilometersPerHour(50))],
            vehicle: ReferenceVehicles.compact,
            startSoC: reserve,
            reserve: reserve
        )
        #expect(envelope.outcome == .alreadyAtOrBelowReserve)
        #expect(envelope.maxReachableDistance == .zero)
        #expect(envelope.socAtMaxReachableDistance == reserve)
    }

    @Test func startingBelowReserveIsAlreadyAtOrBelowReserve() {
        let envelope = ReachabilityEnvelopeCalculator.envelope(
            for: [DrivingSegment(distance: .kilometers(100), expectedSpeed: .kilometersPerHour(50))],
            vehicle: ReferenceVehicles.compact,
            startSoC: StateOfCharge(percentage: 0),
            reserve: StateOfCharge(percentage: 10)
        )
        #expect(envelope.outcome == .alreadyAtOrBelowReserve)
    }

    // MARK: Golden fixtures.

    @Test func wholeRouteReachableWhenWithinBudget() {
        // 200 km at 50 km/h, 20°C: consumed = 136 Wh/km * 200 km = 27_200 Wh.
        // 80% -> 10% reserve over a 40 kWh battery gives a 28_000 Wh budget,
        // so the full segment is reachable with SoC to spare.
        let envelope = ReachabilityEnvelopeCalculator.envelope(
            for: [DrivingSegment(distance: .kilometers(200), expectedSpeed: .kilometersPerHour(50), ambientTemperature: .init(celsius: 20))],
            vehicle: ReferenceVehicles.compact,
            startSoC: StateOfCharge(percentage: 80),
            reserve: StateOfCharge(percentage: 10)
        )
        #expect(envelope.outcome == .allSegmentsReachable)
        #expect(abs(envelope.maxReachableDistance.kilometers - 200) < 1e-6)
        #expect(abs(envelope.socAtMaxReachableDistance.percentage - 12) < 1e-6)
    }

    @Test func reserveCrossedPartwayThroughSegmentIsInterpolatedExactly() {
        // Same 136 Wh/km rate; a 300 km segment exceeds the 28_000 Wh budget,
        // so the reserve is crossed at distance = 300 km * (70 / 102).
        let envelope = ReachabilityEnvelopeCalculator.envelope(
            for: [DrivingSegment(distance: .kilometers(300), expectedSpeed: .kilometersPerHour(50), ambientTemperature: .init(celsius: 20))],
            vehicle: ReferenceVehicles.compact,
            startSoC: StateOfCharge(percentage: 80),
            reserve: StateOfCharge(percentage: 10)
        )
        let expectedDistance = 300.0 * (70.0 / 102.0)
        #expect(envelope.outcome == .stopRequired)
        #expect(abs(envelope.maxReachableDistance.kilometers - expectedDistance) < 1e-6)
        #expect(abs(envelope.socAtMaxReachableDistance.percentage - 10) < 1e-6)
    }

    // MARK: Property-based test — independent closed-form check that a
    // budget-exceeding route is never silently reported as fully reachable
    // (the underflow case a Codex review found the previous version of this
    // test never actually exercised).

    @Test func singleSegmentOutcomeMatchesIndependentClosedForm() {
        var rng = SeededRandomNumberGenerator(seed: 5)
        for _ in 0..<200 {
            let compact = Bool.random(using: &rng)
            let vehicle = compact ? ReferenceVehicles.compact : ReferenceVehicles.flagship
            // 50 km/h matches a `consumptionBySpeed` reference point exactly
            // and no ambient temperature reading is neutral (1.0), so the
            // per-km rate is an exact, independently-computable constant:
            // baseRate + auxiliaryLoad / speed. This keeps the expected
            // value derivation independent of the estimator's interpolation
            // code, not a restatement of it.
            let ratePerKm = compact
                ? 120.0 + 0.8 * 1000 / 50 // 136 Wh/km
                : 140.0 + 1.0 * 1000 / 50 // 160 Wh/km

            let reserve = StateOfCharge(percentage: rng.double(in: 0...30))
            let startSoC = StateOfCharge(percentage: reserve.percentage + rng.double(in: 0.5...70))
            let distanceKm = rng.double(in: 1...3000)

            let capacityWh = vehicle.usableBatteryCapacity.wattHours
            let budgetWh = capacityWh * (startSoC.percentage - reserve.percentage) / 100
            let demandWh = ratePerKm * distanceKm

            let envelope = ReachabilityEnvelopeCalculator.envelope(
                for: [DrivingSegment(distance: .kilometers(distanceKm), expectedSpeed: .kilometersPerHour(50))],
                vehicle: vehicle,
                startSoC: startSoC,
                reserve: reserve
            )

            if demandWh <= budgetWh {
                #expect(envelope.outcome == .allSegmentsReachable)
                let expectedFinalSoC = startSoC.percentage - (demandWh / capacityWh) * 100
                #expect(abs(envelope.maxReachableDistance.kilometers - distanceKm) < 1e-6)
                #expect(abs(envelope.socAtMaxReachableDistance.percentage - expectedFinalSoC) < 1e-6)
            } else {
                // Budget exceeded: the calculator must report that a stop is
                // required at the correct interpolated point, never that
                // the whole (unaffordable) distance is reachable.
                let expectedDistance = distanceKm * (budgetWh / demandWh)
                #expect(envelope.outcome == .stopRequired)
                #expect(abs(envelope.maxReachableDistance.kilometers - expectedDistance) < 1e-6)
                #expect(abs(envelope.socAtMaxReachableDistance.percentage - reserve.percentage) < 1e-6)
            }
        }
    }
}
