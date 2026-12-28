import EVCore
import Testing
@testable import EVDomain

@Suite("Route energy projector")
struct RouteEnergyProjectorTests {
    private func segment(distance: Double, consumed: Double, estimate: Bool = true) -> RouteSegment {
        RouteSegment(
            polyline: Polyline(coordinates: []),
            distance: .kilometers(distance),
            expectedSpeed: .kilometersPerHour(100),
            energyEstimate: estimate ? EnergyEstimate(consumed: .kilowattHours(consumed), recuperated: .zero, confidenceNote: nil) : nil
        )
    }

    @Test func exactSegmentBoundaryConsumesFirstSegment() throws {
        let result = try #require(RouteEnergyProjector.stateOfCharge(atDistance: .kilometers(100), along: [segment(distance: 100, consumed: 20), segment(distance: 100, consumed: 10)], startSoC: .init(percentage: 80), batteryCapacity: .kilowattHours(40)))
        #expect(abs(result.percentage - 30) < 1e-9)
    }

    @Test func partwayThroughSegmentInterpolatesProportionally() throws {
        let result = try #require(RouteEnergyProjector.stateOfCharge(atDistance: .kilometers(50), along: [segment(distance: 100, consumed: 20)], startSoC: .init(percentage: 80), batteryCapacity: .kilowattHours(40)))
        #expect(abs(result.percentage - 55) < 1e-9)
    }

    @Test func invalidDistancesReturnNil() {
        let segments = [segment(distance: 100, consumed: 20)]
        #expect(RouteEnergyProjector.stateOfCharge(atDistance: .kilometers(-1), along: segments, startSoC: .init(percentage: 80), batteryCapacity: .kilowattHours(40)) == nil)
        #expect(RouteEnergyProjector.stateOfCharge(atDistance: .kilometers(101), along: segments, startSoC: .init(percentage: 80), batteryCapacity: .kilowattHours(40)) == nil)
    }

    @Test func missingEstimateAtOrBeforeTargetReturnsNil() {
        let segments = [segment(distance: 100, consumed: 20, estimate: false), segment(distance: 100, consumed: 20)]
        #expect(RouteEnergyProjector.stateOfCharge(atDistance: .kilometers(50), along: segments, startSoC: .init(percentage: 80), batteryCapacity: .kilowattHours(40)) == nil)
        #expect(RouteEnergyProjector.stateOfCharge(atDistance: .kilometers(150), along: segments, startSoC: .init(percentage: 80), batteryCapacity: .kilowattHours(40)) == nil)
    }

    /// Codex review, Slice 8: `StopOptimizer` needs to project SoC across an
    /// arbitrary along-route interval — the SoC at the *previous* stop,
    /// carried forward only over the distance actually driven since then —
    /// not always from the route's absolute start. This is the direct
    /// regression proof for the fix: a delta projection between two
    /// non-zero distances must consume only the energy for that span, not
    /// the whole 0→to span.
    @Test func fromToProjectsOnlyTheIntervalNotTheWholeSpanFromRouteStart() throws {
        let segments = [segment(distance: 100, consumed: 20), segment(distance: 100, consumed: 10)]

        let wholeSpan = try #require(RouteEnergyProjector.stateOfCharge(
            from: .zero, to: .kilometers(200), along: segments, startSoC: .init(percentage: 80), batteryCapacity: .kilowattHours(40)
        ))
        #expect(abs(wholeSpan.percentage - 5) < 1e-9, "20 + 10 = 30 kWh of 40 kWh (75%) consumed from a fresh 80% start: 80% - 75% = 5%")

        // Same destination (200 km), but SoC is now given AT 100 km (as if
        // just departed a stop there), not at the route's start — only the
        // second segment's 10 kWh should be consumed, not 30 kWh again.
        let intervalOnly = try #require(RouteEnergyProjector.stateOfCharge(
            from: .kilometers(100), to: .kilometers(200), along: segments, startSoC: .init(percentage: 80), batteryCapacity: .kilowattHours(40)
        ))
        #expect(abs(intervalOnly.percentage - 55) < 1e-9, "Only the second segment's 10 kWh should be consumed: 80% - 25% = 55%")
    }

    @Test func fromToRejectsAnInvertedOrNegativeRange() {
        let segments = [segment(distance: 100, consumed: 20)]
        #expect(RouteEnergyProjector.stateOfCharge(from: .kilometers(50), to: .kilometers(10), along: segments, startSoC: .init(percentage: 80), batteryCapacity: .kilowattHours(40)) == nil)
        #expect(RouteEnergyProjector.stateOfCharge(from: .kilometers(-1), to: .kilometers(10), along: segments, startSoC: .init(percentage: 80), batteryCapacity: .kilowattHours(40)) == nil)
    }
}
