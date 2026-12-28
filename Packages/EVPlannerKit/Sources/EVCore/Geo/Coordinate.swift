/// A geographic coordinate expressed in decimal degrees.
///
/// Canonically latitude is -90...90 and longitude is -180...180, with both
/// values finite. The initializer does not enforce those constraints; adapter
/// and mapper boundaries are responsible for rejecting invalid coordinates.
public struct Coordinate: Sendable, Codable, Hashable {
    public let latitude: Double
    public let longitude: Double

    public init(latitude: Double, longitude: Double) {
        self.latitude = latitude
        self.longitude = longitude
    }

    public var isValid: Bool {
        latitude.isFinite && longitude.isFinite
            && (-90...90).contains(latitude)
            && (-180...180).contains(longitude)
    }
}
