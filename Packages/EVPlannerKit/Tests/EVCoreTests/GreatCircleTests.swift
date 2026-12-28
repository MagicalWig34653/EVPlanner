import Testing
@testable import EVCore

@Suite("Great-circle distance")
struct GreatCircleTests {
    @Test func munichToNurembergMatchesKnownDistance() {
        let munich = Coordinate(latitude: 48.1351, longitude: 11.5820)
        let nuremberg = Coordinate(latitude: 49.4521, longitude: 11.0767)

        // Independently verified with the documented IUGG mean radius and
        // haversine formula: approximately 151.2 km for these city coordinates.
        let distance = munich.greatCircleDistance(to: nuremberg)
        #expect(abs(distance.kilometers - 151.2) < 2)
    }

    @Test func distanceIsSymmetricForSeveralPairs() {
        let pairs = [
            (Coordinate(latitude: 0, longitude: 0), Coordinate(latitude: 1, longitude: 1)),
            (Coordinate(latitude: 48.1351, longitude: 11.5820), Coordinate(latitude: 49.4521, longitude: 11.0767)),
            (Coordinate(latitude: -33.8688, longitude: 151.2093), Coordinate(latitude: 35.6762, longitude: 139.6503)),
        ]

        for (a, b) in pairs {
            #expect(abs(a.greatCircleDistance(to: b).meters - b.greatCircleDistance(to: a).meters) < 1e-9)
        }
    }

    @Test func identicalCoordinatesHaveZeroDistance() {
        let coordinate = Coordinate(latitude: 12.34, longitude: -56.78)
        #expect(coordinate.greatCircleDistance(to: coordinate) == .zero)
    }

    @Test func antimeridianCrossingUsesShortPath() {
        let east = Coordinate(latitude: 0, longitude: 179.9)
        let west = Coordinate(latitude: 0, longitude: -179.9)
        let distance = east.greatCircleDistance(to: west)

        #expect(abs(distance.kilometers - 22.24) < 0.1)
        #expect(distance.kilometers < 25)
    }
}
