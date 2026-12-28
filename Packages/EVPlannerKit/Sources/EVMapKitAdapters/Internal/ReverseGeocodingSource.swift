import EVCore

/// Core-Location-free seam used by the public reverse-geocoding adapter.
protocol ReverseGeocodingSource: Sendable {
    func reverseGeocode(_ coordinate: Coordinate) async throws -> ReverseGeocodingDTO
}
