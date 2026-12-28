import CoreLocation
import EVCore
import MapKit

extension Coordinate {
    var locationCoordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}

extension CLLocationCoordinate2D {
    var coordinate: Coordinate {
        Coordinate(latitude: latitude, longitude: longitude)
    }
}

extension MKPolyline {
    var coordinates: [Coordinate] {
        var mapKitCoordinates = Array(
            repeating: CLLocationCoordinate2D(),
            count: pointCount
        )
        getCoordinates(&mapKitCoordinates, range: NSRange(location: 0, length: pointCount))
        return mapKitCoordinates.map(\.coordinate)
    }
}

// ADR-0025 raised the deployment floor to iOS/macOS 26, so the
// MKMapItem(location:address:) construction API (26+) applies unconditionally
// — no `#available` branch or deprecated `MKPlacemark`/`MKMapItem(placemark:)`
// fallback is needed anymore.
func makeMapItem(coordinate: Coordinate) -> MKMapItem {
    MKMapItem(
        location: CLLocation(
            latitude: coordinate.latitude,
            longitude: coordinate.longitude
        ),
        address: nil
    )
}
