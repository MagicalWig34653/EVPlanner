import Foundation

/// An axis-aligned geographic bounding box.
public struct BoundingBox: Sendable, Codable, Hashable {
    public let southWest: Coordinate
    public let northEast: Coordinate

    public init(southWest: Coordinate, northEast: Coordinate) {
        self.southWest = southWest
        self.northEast = northEast
    }

    /// Returns whether `coordinate` lies inside or on the box's boundary.
    /// This is a naive longitude comparison: boxes crossing the antimeridian
    /// are not specially handled.
    public func contains(_ coordinate: Coordinate) -> Bool {
        coordinate.latitude >= southWest.latitude
            && coordinate.latitude <= northEast.latitude
            && coordinate.longitude >= southWest.longitude
            && coordinate.longitude <= northEast.longitude
    }

    /// Returns the smallest axis-aligned box containing both boxes.
    /// This is naive at the antimeridian; longitudes near -180 and 180 are
    /// treated as far apart rather than as adjacent.
    public func union(_ other: BoundingBox) -> BoundingBox {
        BoundingBox(
            southWest: Coordinate(
                latitude: min(southWest.latitude, other.southWest.latitude),
                longitude: min(southWest.longitude, other.southWest.longitude)
            ),
            northEast: Coordinate(
                latitude: max(northEast.latitude, other.northEast.latitude),
                longitude: max(northEast.longitude, other.northEast.longitude)
            )
        )
    }

    /// Grows each edge outward by approximately `distance`.
    ///
    /// This converts meters to latitude/longitude degrees using a planar
    /// approximation at the box center. It is not geodesically exact and is
    /// incorrect near the poles and across the antimeridian.
    public func expanded(byMeters distance: Distance) -> BoundingBox {
        guard distance.meters.isFinite, distance.meters > 0 else { return self }

        let latitudeDelta = distance.meters / 111_320
        let centerLatitudeRadians = center.latitude * .pi / 180
        let longitudeDelta = distance.meters / (111_320 * abs(cos(centerLatitudeRadians)))
        return BoundingBox(
            southWest: Coordinate(
                latitude: southWest.latitude - latitudeDelta,
                longitude: southWest.longitude - longitudeDelta
            ),
            northEast: Coordinate(
                latitude: northEast.latitude + latitudeDelta,
                longitude: northEast.longitude + longitudeDelta
            )
        )
    }

    public var center: Coordinate {
        Coordinate(
            latitude: (southWest.latitude + northEast.latitude) / 2,
            longitude: (southWest.longitude + northEast.longitude) / 2
        )
    }
}
