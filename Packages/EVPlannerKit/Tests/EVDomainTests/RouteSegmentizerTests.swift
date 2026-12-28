import EVCore
import Testing
@testable import EVDomain

@Suite("RouteSegmentizer")
struct RouteSegmentizerTests {
    private func line(from longitude: Double = 0, to endLongitude: Double = 0.03) -> Polyline {
        Polyline(coordinates: [
            Coordinate(latitude: 0, longitude: longitude),
            Coordinate(latitude: 0, longitude: endLongitude),
        ])
    }

    private func route(
        polyline: Polyline? = nil,
        totalDistance: Distance = .kilometers(3),
        expectedTravelTime: Duration = .seconds(180),
        steps: [RouteSkeleton.Step]? = nil
    ) -> RouteSkeleton {
        let routePolyline = polyline ?? line()
        return RouteSkeleton(
            polyline: routePolyline,
            totalDistance: totalDistance,
            expectedTravelTime: expectedTravelTime,
            steps: steps ?? [.init(polyline: routePolyline, distance: totalDistance)]
        )
    }

    @Test func zeroTotalDistanceProducesNoSegments() {
        #expect(RouteSegmentizer.segments(for: route(totalDistance: .zero)).isEmpty)
    }

    @Test func zeroTravelTimeProducesNoSegments() {
        #expect(RouteSegmentizer.segments(for: route(expectedTravelTime: .zero)).isEmpty)
    }

    @Test func fewerThanTwoRoutePolylinePointsProducesNoSegments() {
        let polyline = Polyline(coordinates: [Coordinate(latitude: 0, longitude: 0)])
        #expect(RouteSegmentizer.segments(for: route(polyline: polyline)).isEmpty)
    }

    @Test func stepExactlyOneSamplingIntervalProducesOneSegment() {
        let polyline = line(to: 0.01)
        let skeleton = route(
            polyline: polyline,
            totalDistance: .kilometers(1),
            steps: [.init(polyline: polyline, distance: .kilometers(1))]
        )
        #expect(RouteSegmentizer.segments(for: skeleton).count == 1)
    }

    @Test func threeSamplingIntervalsProduceApproximatelyThreeSegmentsAndPreserveReportedDistance() {
        let skeleton = route()
        let segments = RouteSegmentizer.segments(for: skeleton)
        let summedDistance = segments.reduce(0.0) { $0 + $1.distance.meters }

        #expect(abs(segments.count - 3) <= 1)
        #expect(abs(summedDistance - skeleton.steps[0].distance.meters) < 1e-6)
    }

    @Test func zeroDistanceOnlyStepFallsBackToWholeRoutePolyline() {
        let routePolyline = line()
        let zeroStep = RouteSkeleton.Step(
            polyline: Polyline(coordinates: [routePolyline.coordinates[0]]),
            distance: .zero
        )
        let skeleton = route(polyline: routePolyline, steps: [zeroStep])
        let segments = RouteSegmentizer.segments(for: skeleton)

        #expect(!segments.isEmpty)
        #expect(segments.first?.polyline.coordinates.first == routePolyline.coordinates.first)
        #expect(abs((segments.last?.polyline.coordinates.last?.latitude ?? .infinity) - routePolyline.coordinates.last!.latitude) < 1e-12)
        #expect(abs((segments.last?.polyline.coordinates.last?.longitude ?? .infinity) - routePolyline.coordinates.last!.longitude) < 1e-12)
        #expect(abs(segments.reduce(0.0) { $0 + $1.distance.meters } - skeleton.totalDistance.meters) < 1e-6)
    }

    @Test func totalConsumedEnergyIsInvariantToSamplingInterval() {
        let skeleton = route(totalDistance: .kilometers(12), expectedTravelTime: .seconds(720))
        let defaultSegments = RouteSegmentizer.segments(for: skeleton)
        let fineSegments = RouteSegmentizer.segments(for: skeleton, samplingInterval: .meters(125))

        func totalConsumed(_ segments: [RouteSegment]) -> Double {
            segments.reduce(0) {
                $0 + SegmentEnergyEstimator.estimate($1.drivingSegment(), vehicle: ReferenceVehicles.compact).consumed.wattHours
            }
        }

        #expect(abs(totalConsumed(defaultSegments) - totalConsumed(fineSegments)) < 1e-6)
    }

    @Test func extremelyTinySamplingIntervalDoesNotCrashAndBoundsOutputSize() {
        // Regression for a Codex stop-hook finding: a finite-but-tiny
        // samplingInterval relative to step distance previously reached a
        // bare Int(ceil(...)) that traps once the ratio exceeds Int's
        // representable range.
        let skeleton = route(totalDistance: .kilometers(3), expectedTravelTime: .seconds(150))
        let segments = RouteSegmentizer.segments(for: skeleton, samplingInterval: .meters(1e-15))

        #expect(!segments.isEmpty)
        #expect(segments.count <= 1_000_000)
        #expect(abs(segments.reduce(0.0) { $0 + $1.distance.meters } - skeleton.steps[0].distance.meters) < 1e-3)
    }

    @Test func emittedSegmentsUseUniformRouteSpeed() {
        let skeleton = route(totalDistance: .kilometers(3), expectedTravelTime: .seconds(150))
        let expected = Speed(
            metersPerSecond: skeleton.totalDistance.meters / skeleton.expectedTravelTime.seconds
        )
        let segments = RouteSegmentizer.segments(for: skeleton)

        #expect(!segments.isEmpty)
        #expect(segments.allSatisfy { $0.expectedSpeed == expected })
    }
}

@Suite("RouteSegment driving-segment adaptation")
struct RouteSegmentDrivingSegmentTests {
    @Test func carriesEnergyInputsThroughUnchanged() {
        let polyline = Polyline(coordinates: [
            Coordinate(latitude: 0, longitude: 0),
            Coordinate(latitude: 0, longitude: 0.01),
        ])
        let combinations: [(Distance?, Temperature?)] = [
            (nil, nil),
            (.meters(42), nil),
            (nil, .init(celsius: -5)),
            (.meters(-30), .init(celsius: 23)),
        ]

        for (elevation, temperature) in combinations {
            let routeSegment = RouteSegment(
                polyline: polyline,
                distance: .kilometers(2.5),
                expectedSpeed: .kilometersPerHour(75),
                elevationDelta: elevation,
                ambientTemperature: temperature
            )
            let drivingSegment = routeSegment.drivingSegment()

            #expect(drivingSegment.distance == routeSegment.distance)
            #expect(drivingSegment.expectedSpeed == routeSegment.expectedSpeed)
            #expect(drivingSegment.elevationDelta == routeSegment.elevationDelta)
            #expect(drivingSegment.ambientTemperature == routeSegment.ambientTemperature)
        }
    }
}
