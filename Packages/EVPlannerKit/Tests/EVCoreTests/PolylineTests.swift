import Testing
@testable import EVCore

@Suite("Polyline")
struct PolylineTests {
    private let points = [
        Coordinate(latitude: 0, longitude: 0),
        Coordinate(latitude: 0, longitude: 0.01),
        Coordinate(latitude: 0, longitude: 0.03),
    ]

    @Test func geometricLengthSumsConsecutiveSegments() {
        let polyline = Polyline(coordinates: points)
        let expected = points[0].greatCircleDistance(to: points[1])
            + points[1].greatCircleDistance(to: points[2])
        #expect(abs(polyline.geometricLength.meters - expected.meters) < 1e-9)
    }

    @Test func cumulativeLengthsDescribeEntirePolyline() {
        let polyline = Polyline(coordinates: points)
        let cumulative = polyline.cumulativeLengths

        #expect(cumulative.count == points.count)
        #expect(cumulative.first == .zero)
        #expect(zip(cumulative, cumulative.dropFirst()).allSatisfy { $0 <= $1 })
        #expect(cumulative.last == polyline.geometricLength)
        #expect(Polyline(coordinates: []).cumulativeLengths.isEmpty)
        #expect(Polyline(coordinates: [points[0]]).cumulativeLengths.isEmpty)
    }

    @Test func slicingFullRangePreservesEndpoints() {
        let polyline = Polyline(coordinates: points)
        let slice = polyline.slice(from: .zero, to: polyline.geometricLength)
        #expect(slice.coordinates.first == points.first)
        #expect(slice.coordinates.last == points.last)
    }

    @Test func slicingZeroLengthAtMidpointCollapsesToOneCoordinate() {
        let polyline = Polyline(coordinates: points)
        let midpoint = polyline.geometricLength * 0.5
        let slice = polyline.slice(from: midpoint, to: midpoint)
        #expect(slice.coordinates.count == 1)
        #expect(abs(slice.geometricLength.meters) < 1e-9)
    }

    @Test func slicingClampsOutOfRangeInputs() {
        let polyline = Polyline(coordinates: points)
        let slice = polyline.slice(from: .meters(-1_000), to: .kilometers(1_000))
        #expect(slice.coordinates.first == points.first)
        #expect(slice.coordinates.last == points.last)
    }

    @Test func splittingIntoQuartersPreservesLength() {
        let polyline = Polyline(coordinates: [points[0], points[2]])
        let length = polyline.geometricLength
        let pieces = polyline.split(everyGeometricDistance: length * 0.25)
        let sum = pieces.reduce(0.0) { $0 + $1.geometricLength.meters }

        #expect(pieces.count == 4)
        #expect(abs(sum - length.meters) < 1e-6)
    }

    @Test func splittingDegeneratePolylinesReturnsNoPieces() {
        #expect(Polyline(coordinates: []).split(everyGeometricDistance: .meters(1)).isEmpty)
        #expect(Polyline(coordinates: [points[0]]).split(everyGeometricDistance: .meters(1)).isEmpty)
    }

    @Test func invalidSplitIntervalsReturnWholePolyline() {
        let polyline = Polyline(coordinates: points)
        for interval in [Distance.zero, .meters(-1), .meters(.infinity), .meters(.nan)] {
            #expect(polyline.split(everyGeometricDistance: interval) == [polyline])
        }
    }

    @Test func extremelyTinyValidIntervalDoesNotCrashAndBoundsPieceCount() {
        // Regression for a Codex stop-hook finding: a finite-but-tiny,
        // positive interval previously reached a bare Int(ceil(...)) that
        // traps once total/interval exceeds Int's representable range.
        let polyline = Polyline(coordinates: points)
        let pieces = polyline.split(everyGeometricDistance: .meters(1e-15))

        #expect(!pieces.isEmpty)
        #expect(pieces.count <= 1_000_000)
    }
}
