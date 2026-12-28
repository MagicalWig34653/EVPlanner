import EVCore
import EVDomain
import Testing
@testable import EVFeaturePlanning

@Suite("RouteEnergyPreviewRow")
struct RouteEnergyPreviewRowTests {
    @Test func aggregatesSegmentDistanceAndTreatsMissingEnergyAsZero() {
        let polyline = Polyline(coordinates: [
            Coordinate(latitude: 52.5, longitude: 13.4),
            Coordinate(latitude: 52.6, longitude: 13.5),
        ])
        let segments = [
            RouteSegment(
                polyline: polyline,
                distance: .kilometers(12),
                expectedSpeed: .kilometersPerHour(80),
                energyEstimate: EnergyEstimate(consumed: .kilowattHours(2), recuperated: .zero)
            ),
            RouteSegment(
                polyline: polyline,
                distance: .kilometers(8),
                expectedSpeed: .kilometersPerHour(60),
                energyEstimate: nil
            ),
            RouteSegment(
                polyline: polyline,
                distance: .kilometers(5),
                expectedSpeed: .kilometersPerHour(50),
                energyEstimate: EnergyEstimate(consumed: .kilowattHours(1.5), recuperated: .zero)
            ),
        ]
        let candidate = RouteCandidate(
            polyline: polyline,
            segments: segments,
            expectedTravelTime: .seconds(1_200),
            trafficAware: false
        )
        let envelope = ReachabilityEnvelope(
            maxReachableDistance: .kilometers(25),
            socAtMaxReachableDistance: StateOfCharge(percentage: 60),
            outcome: .allSegmentsReachable
        )

        let row = RouteEnergyPreviewRow(candidate: candidate, envelope: envelope)

        #expect(row.totalDistance == .kilometers(25))
        #expect(row.totalEnergyConsumed == .kilowattHours(3.5))
    }
}
