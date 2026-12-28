import EVCore

/// Resolves the country containing a geographic coordinate.
///
/// A `nil` return value is a successful geocode whose placemark contains no
/// country information, as can happen over open ocean. This is distinct from
/// ``ReverseGeocodingError/noResult``, which means the provider did not produce
/// a placemark at all.
public protocol ReverseGeocodingPort: Sendable {
    func countryCode(at coordinate: Coordinate) async throws -> ISOCountryCode?
}
