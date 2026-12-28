import Testing
@testable import EVCore

@Suite("Polyline nearest point")
struct PolylineNearestPointTests {
    private let line = Polyline(coordinates: [
        Coordinate(latitude: 0, longitude: 0),
        Coordinate(latitude: 0, longitude: 1),
        Coordinate(latitude: 0, longitude: 2),
    ])

    @Test func pointOnPolylineHasZeroDistance() throws {
        let result = try #require(line.nearestPoint(to: Coordinate(latitude: 0, longitude: 0.5)))
        #expect(result.distanceFromRoute.meters < 0.001)
        #expect(abs(result.coordinate.longitude - 0.5) < 1e-12)
    }

    @Test func offRoutePointProjectsOntoSegmentInterior() throws {
        let result = try #require(line.nearestPoint(to: Coordinate(latitude: 0.2, longitude: 0.4)))
        #expect(abs(result.coordinate.latitude) < 1e-12)
        #expect(abs(result.coordinate.longitude - 0.4) < 1e-12)
    }

    @Test func pointsBeyondEndsClampToEndpoints() throws {
        let before = try #require(line.nearestPoint(to: Coordinate(latitude: 0, longitude: -1)))
        let after = try #require(line.nearestPoint(to: Coordinate(latitude: 0, longitude: 3)))
        #expect(before.coordinate == line.coordinates.first)
        #expect(after.coordinate == line.coordinates.last)
    }

    @Test func distanceAlongRouteMatchesCumulativeVertexDistances() throws {
        let first = try #require(line.nearestPoint(to: line.coordinates[1]))
        let second = try #require(line.nearestPoint(to: line.coordinates[2]))
        #expect(abs(first.distanceAlongRoute.meters - line.cumulativeLengths[1].meters) < 0.001)
        #expect(abs(second.distanceAlongRoute.meters - line.cumulativeLengths[2].meters) < 0.001)
        #expect(first.distanceAlongRoute < second.distanceAlongRoute)
    }

    @Test func fewerThanTwoCoordinatesReturnsNil() {
        #expect(Polyline(coordinates: []).nearestPoint(to: Coordinate(latitude: 0, longitude: 0)) == nil)
        #expect(Polyline(coordinates: [Coordinate(latitude: 0, longitude: 0)]).nearestPoint(to: Coordinate(latitude: 0, longitude: 0)) == nil)
    }
}
