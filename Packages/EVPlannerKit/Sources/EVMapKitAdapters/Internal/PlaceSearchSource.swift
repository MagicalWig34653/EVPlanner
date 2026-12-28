import EVCore

/// MapKit-free by design: `near` is an `EVCore.Coordinate`, not `MKCoordinateRegion`,
/// so this seam (and everything above `MKLocalSearchPlaceSearchSource`, the one file
/// that constructs `MKCoordinateRegion`) stays free of MapKit types.
protocol PlaceSearchSource: Sendable {
    func search(query: String, near: Coordinate?) async throws -> PlaceSearchResponseDTO
}
