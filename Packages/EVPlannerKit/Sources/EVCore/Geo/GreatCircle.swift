import Foundation

public extension Coordinate {
    /// The Haversine distance to `other`, using the IUGG mean spherical Earth
    /// radius of 6,371,008.8 meters.
    ///
    /// This is antimeridian-safe, but it is not an ellipsoidal Vincenty or
    /// Karney calculation and therefore has a known error of approximately 0.5%.
    func greatCircleDistance(to other: Coordinate) -> Distance {
        guard self != other else { return .zero }

        let radiansPerDegree = Double.pi / 180
        let latitude1 = latitude * radiansPerDegree
        let latitude2 = other.latitude * radiansPerDegree
        let latitudeDelta = (other.latitude - latitude) * radiansPerDegree
        let longitudeDelta = (other.longitude - longitude) * radiansPerDegree

        let latitudeTerm = sin(latitudeDelta / 2)
        let longitudeTerm = sin(longitudeDelta / 2)
        let haversine = latitudeTerm * latitudeTerm
            + cos(latitude1) * cos(latitude2) * longitudeTerm * longitudeTerm
        let centralAngle = 2 * atan2(sqrt(max(0, haversine)), sqrt(max(0, 1 - haversine)))

        return .meters(6_371_008.8 * centralAngle)
    }
}
