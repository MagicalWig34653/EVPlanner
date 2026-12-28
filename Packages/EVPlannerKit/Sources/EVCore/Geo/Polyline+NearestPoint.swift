import Foundation

public extension Polyline {
    struct NearestPointResult: Sendable, Equatable {
        public let coordinate: Coordinate
        public let distanceAlongRoute: Distance
        public let distanceFromRoute: Distance

        public init(coordinate: Coordinate, distanceAlongRoute: Distance, distanceFromRoute: Distance) {
            self.coordinate = coordinate
            self.distanceAlongRoute = distanceAlongRoute
            self.distanceFromRoute = distanceFromRoute
        }
    }

    /// Finds the closest point by projecting onto each segment in linear
    /// latitude/longitude space. Like `slice(from:to:)`, this planar
    /// interpolation is not geodesically exact and is wrong across the
    /// antimeridian. Reported distances use great-circle distance.
    func nearestPoint(to coordinate: Coordinate) -> NearestPointResult? {
        guard coordinates.count >= 2 else { return nil }

        let cumulative = cumulativeLengths
        var nearest: NearestPointResult?

        for index in 0..<(coordinates.count - 1) {
            let start = coordinates[index]
            let end = coordinates[index + 1]
            let latitudeDelta = end.latitude - start.latitude
            let longitudeDelta = end.longitude - start.longitude
            let denominator = latitudeDelta * latitudeDelta + longitudeDelta * longitudeDelta
            let rawFraction = denominator == 0
                ? 0
                : ((coordinate.latitude - start.latitude) * latitudeDelta
                    + (coordinate.longitude - start.longitude) * longitudeDelta) / denominator
            let fraction = min(max(rawFraction, 0), 1)
            let projected = Coordinate(
                latitude: start.latitude + latitudeDelta * fraction,
                longitude: start.longitude + longitudeDelta * fraction
            )
            let distanceFromRoute = coordinate.greatCircleDistance(to: projected)
            let result = NearestPointResult(
                coordinate: projected,
                distanceAlongRoute: cumulative[index] + start.greatCircleDistance(to: projected),
                distanceFromRoute: distanceFromRoute
            )
            if nearest == nil || distanceFromRoute < nearest!.distanceFromRoute {
                nearest = result
            }
        }
        return nearest
    }
}
