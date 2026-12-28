import EVCore
import Testing
@testable import EVDomain

@Suite("CorridorTiler")
struct CorridorTilerTests {
    @Test func emptyPolylineProducesEmptyCorridor() {
        let corridor = CorridorTiler.tiles(
            along: Polyline(coordinates: []),
            corridorHalfWidth: .meters(100),
            maxTileSpan: .kilometers(10)
        )
        #expect(corridor.tiles.isEmpty)
    }

    @Test func singleCoordinateProducesOneExpandedTile() {
        let coordinate = Coordinate(latitude: 48.1, longitude: 11.5)
        let corridor = CorridorTiler.tiles(
            along: Polyline(coordinates: [coordinate]),
            corridorHalfWidth: .meters(100),
            maxTileSpan: .kilometers(10)
        )

        #expect(corridor.tiles.count == 1)
        #expect(corridor.tiles[0].contains(coordinate))
        #expect(corridor.tiles[0].southWest.latitude < coordinate.latitude)
    }

    @Test func shortStraightRouteUsesOneTileContainingEveryVertex() {
        let coordinates = coordinatesAtLongitudes([11, 11.01, 11.02])
        let corridor = CorridorTiler.tiles(
            along: Polyline(coordinates: coordinates),
            corridorHalfWidth: .meters(100),
            maxTileSpan: .kilometers(20)
        )

        #expect(corridor.tiles.count == 1)
        #expect(coordinates.allSatisfy(corridor.tiles[0].contains))
    }

    @Test func longStraightRouteUsesOverlappingTilesWithCompleteCoverage() {
        let coordinates = coordinatesAtLongitudes([11, 11.03, 11.06, 11.09, 11.12])
        let maxTileSpan = Distance.kilometers(6)
        let corridor = CorridorTiler.tiles(
            along: Polyline(coordinates: coordinates),
            corridorHalfWidth: .meters(100),
            maxTileSpan: maxTileSpan
        )

        #expect(corridor.tiles.count > 1)
        #expect(coordinates.allSatisfy { coordinate in
            corridor.tiles.contains { $0.contains(coordinate) }
        })
        for index in 0..<(corridor.tiles.count - 1) {
            #expect(overlap(corridor.tiles[index], corridor.tiles[index + 1]))
        }
        // Codex review, Slice 7: every tile's own diagonal must respect the
        // configured budget, not just contain the right vertices — a prior
        // version silently produced oversized tiles here.
        for tile in corridor.tiles {
            #expect(tile.southWest.greatCircleDistance(to: tile.northEast) <= maxTileSpan)
        }
    }

    /// Consecutive vertices far enough apart that even their tight
    /// two-point box would exceed `maxTileSpan` must be bisected into
    /// multiple tiles, each still respecting the span budget (Codex review,
    /// Slice 7 — the prior version closed a tile at exactly this pair
    /// without checking whether the pair itself already violated the cap).
    @Test func vertexGapWiderThanOneTileIsSubdividedWithinBudget() {
        let coordinates = coordinatesAtLongitudes([11, 11.5])
        let maxTileSpan = Distance.kilometers(6)
        let corridor = CorridorTiler.tiles(
            along: Polyline(coordinates: coordinates),
            corridorHalfWidth: .meters(100),
            maxTileSpan: maxTileSpan
        )

        #expect(corridor.tiles.count > 1)
        for tile in corridor.tiles {
            #expect(tile.southWest.greatCircleDistance(to: tile.northEast) <= maxTileSpan)
        }
        #expect(coordinates.allSatisfy { coordinate in
            corridor.tiles.contains { $0.contains(coordinate) }
        })
    }

    /// A single vertex's own expanded point-box can legitimately exceed
    /// `maxTileSpan` when `corridorHalfWidth` is configured comparable to
    /// the span budget — no subdivision of the *route* can shrink that, so
    /// this is the one documented exception to the span guarantee, not a
    /// bug.
    @Test func singleVertexWiderThanBudgetIsAnHonestException() {
        let coordinate = Coordinate(latitude: 48, longitude: 11)
        let corridor = CorridorTiler.tiles(
            along: Polyline(coordinates: [coordinate]),
            corridorHalfWidth: .kilometers(10),
            maxTileSpan: .kilometers(1)
        )

        #expect(corridor.tiles.count == 1)
        #expect(corridor.tiles[0].contains(coordinate))
        #expect(corridor.tiles[0].southWest.greatCircleDistance(to: corridor.tiles[0].northEast) > .kilometers(1))
    }

    /// The second honest exception (Codex review, Slice 7, found in a
    /// re-review of the first fix): recursive bisection is capped at 20
    /// levels to guarantee termination. A gap this large relative to the
    /// budget — New York to Tokyo, a scale no real `RouteCandidate`
    /// polyline would ever produce between consecutive vertices — forces
    /// the cap, so the resulting tile can still exceed `maxTileSpan`. The
    /// test's real assertion is termination itself: this must return
    /// promptly rather than recursing without bound.
    @Test func pathologicallyLargeGapTerminatesViaDepthCapAsASecondHonestException() {
        let coordinates = [
            Coordinate(latitude: 40.7, longitude: -74.0),
            Coordinate(latitude: 35.7, longitude: 139.7),
        ]
        let corridor = CorridorTiler.tiles(
            along: Polyline(coordinates: coordinates),
            corridorHalfWidth: .meters(10),
            maxTileSpan: .meters(1)
        )

        #expect(!corridor.tiles.isEmpty)
        #expect(coordinates.allSatisfy { coordinate in
            corridor.tiles.contains { $0.contains(coordinate) }
        })
        #expect(
            corridor.tiles.contains { $0.southWest.greatCircleDistance(to: $0.northEast) > .meters(1) },
            "The depth cap must still terminate even though it cannot always meet a budget this tiny relative to the gap"
        )
    }

    @Test func bentRouteRetainsCoverageAtBend() {
        let coordinates = [
            Coordinate(latitude: 48, longitude: 11),
            Coordinate(latitude: 48, longitude: 11.04),
            Coordinate(latitude: 48.04, longitude: 11.04),
            Coordinate(latitude: 48.08, longitude: 11.04),
        ]
        let corridor = CorridorTiler.tiles(
            along: Polyline(coordinates: coordinates),
            corridorHalfWidth: .meters(150),
            maxTileSpan: .kilometers(6)
        )

        #expect(coordinates.allSatisfy { coordinate in
            corridor.tiles.contains { $0.contains(coordinate) }
        })
    }

    @Test(arguments: [Distance.zero, .meters(-1)])
    func invalidMaximumSpanProducesEmptyCorridor(maximumSpan: Distance) {
        let corridor = CorridorTiler.tiles(
            along: Polyline(coordinates: coordinatesAtLongitudes([11, 12])),
            corridorHalfWidth: .meters(100),
            maxTileSpan: maximumSpan
        )
        #expect(corridor.tiles.isEmpty)
    }

    private func coordinatesAtLongitudes(_ longitudes: [Double]) -> [Coordinate] {
        longitudes.map { Coordinate(latitude: 48, longitude: $0) }
    }

    private func overlap(_ first: BoundingBox, _ second: BoundingBox) -> Bool {
        max(first.southWest.latitude, second.southWest.latitude)
            <= min(first.northEast.latitude, second.northEast.latitude)
            && max(first.southWest.longitude, second.southWest.longitude)
            <= min(first.northEast.longitude, second.northEast.longitude)
    }
}
