import Testing
@testable import EVCore

@Suite("BoundingBox")
struct BoundingBoxTests {
    @Test func containsInsideOutsideAndBoundaryCoordinates() {
        let box = BoundingBox(
            southWest: Coordinate(latitude: 48, longitude: 11),
            northEast: Coordinate(latitude: 49, longitude: 12)
        )

        #expect(box.contains(Coordinate(latitude: 48.5, longitude: 11.5)))
        #expect(box.contains(Coordinate(latitude: 48, longitude: 11.5)))
        #expect(box.contains(Coordinate(latitude: 49, longitude: 12)))
        #expect(!box.contains(Coordinate(latitude: 47.9, longitude: 11.5)))
        #expect(!box.contains(Coordinate(latitude: 48.5, longitude: 12.1)))
    }

    @Test func unionContainsDisjointBoxes() {
        let first = BoundingBox(
            southWest: Coordinate(latitude: 1, longitude: 2),
            northEast: Coordinate(latitude: 3, longitude: 4)
        )
        let second = BoundingBox(
            southWest: Coordinate(latitude: 5, longitude: 6),
            northEast: Coordinate(latitude: 7, longitude: 8)
        )

        #expect(first.union(second) == BoundingBox(
            southWest: Coordinate(latitude: 1, longitude: 2),
            northEast: Coordinate(latitude: 7, longitude: 8)
        ))
    }

    @Test func unionContainsOverlappingBoxes() {
        let first = BoundingBox(
            southWest: Coordinate(latitude: 1, longitude: 2),
            northEast: Coordinate(latitude: 5, longitude: 6)
        )
        let second = BoundingBox(
            southWest: Coordinate(latitude: 3, longitude: 4),
            northEast: Coordinate(latitude: 7, longitude: 8)
        )

        #expect(first.union(second) == BoundingBox(
            southWest: Coordinate(latitude: 1, longitude: 2),
            northEast: Coordinate(latitude: 7, longitude: 8)
        ))
    }

    @Test func longitudeExpansionAccountsForMeridianConvergence() {
        let distance = Distance.kilometers(1)
        let equator = BoundingBox(
            southWest: Coordinate(latitude: 0, longitude: 10),
            northEast: Coordinate(latitude: 0, longitude: 10)
        ).expanded(byMeters: distance)
        let highLatitude = BoundingBox(
            southWest: Coordinate(latitude: 60, longitude: 10),
            northEast: Coordinate(latitude: 60, longitude: 10)
        ).expanded(byMeters: distance)

        let equatorDelta = equator.northEast.longitude - 10
        let highLatitudeDelta = highLatitude.northEast.longitude - 10
        #expect(highLatitudeDelta > equatorDelta)
        #expect(highLatitudeDelta > equatorDelta * 1.9)
    }

    @Test func centerAveragesBothAxes() {
        let box = BoundingBox(
            southWest: Coordinate(latitude: 10, longitude: 20),
            northEast: Coordinate(latitude: 14, longitude: 28)
        )

        #expect(box.center == Coordinate(latitude: 12, longitude: 24))
    }
}
