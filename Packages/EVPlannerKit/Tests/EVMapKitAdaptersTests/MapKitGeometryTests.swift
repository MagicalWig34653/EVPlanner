import EVCore
import MapKit
import Testing
@testable import EVMapKitAdapters

@Suite("MapKit geometry")
struct MapKitGeometryTests {
    @Test func polylineCoordinatesRoundTrip() {
        var input = [
            CLLocationCoordinate2D(latitude: 52.500_123_456, longitude: 13.400_123_456),
            CLLocationCoordinate2D(latitude: 52.510_654_321, longitude: 13.410_654_321),
            CLLocationCoordinate2D(latitude: 52.520_111_111, longitude: 13.420_111_111),
        ]
        let polyline = MKPolyline(coordinates: &input, count: input.count)
        let output = polyline.coordinates

        #expect(output.count == input.count)
        for (actual, expected) in zip(output, input) {
            #expect(abs(actual.latitude - expected.latitude) < 1e-6)
            #expect(abs(actual.longitude - expected.longitude) < 1e-6)
        }
    }

    // ADR-0025 raised the deployment floor to iOS/macOS 26, so `mapItem.location`
    // (26+) applies unconditionally — no `#available` branch or deprecated
    // `mapItem.placemark` fallback is needed anymore.
    @Test func mapItemPreservesCoordinate() {
        let coordinate = Coordinate(latitude: 52.520_008, longitude: 13.404_954)
        let mapItem = makeMapItem(coordinate: coordinate)
        let actual = mapItem.location.coordinate

        #expect(abs(actual.latitude - coordinate.latitude) < 1e-9)
        #expect(abs(actual.longitude - coordinate.longitude) < 1e-9)
    }
}
