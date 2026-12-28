import EVApplication
import EVCore
import EVDomain
import Foundation

func mapPlaceSearchResponse(
    _ dto: PlaceSearchResponseDTO,
    limit: Int,
    makeSuggestionID: @Sendable () -> UUID
) throws -> [PlaceSuggestion] {
    // DirectionsResponseMapper maps an empty provider response to
    // DirectionsError.noRouteFound. Keep the same adapter contract here so a
    // completed search is distinguishable from the use case's idle empty array.
    guard !dto.items.isEmpty else {
        throw PlaceSearchError.noResults
    }

    return try dto.items.prefix(limit).enumerated().map { index, item in
        let name = item.name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !name.isEmpty else {
            throw PlaceSearchError.invalidResponse("Place \(index) has no name")
        }

        let coordinate = Coordinate(latitude: item.latitude, longitude: item.longitude)
        guard coordinate.isValid else {
            throw PlaceSearchError.invalidResponse("Place \(index) has an invalid coordinate")
        }

        let subtitle = item.subtitle?.trimmingCharacters(in: .whitespacesAndNewlines)
        return PlaceSuggestion(
            id: makeSuggestionID(),
            name: name,
            subtitle: subtitle?.isEmpty == false ? subtitle : nil,
            coordinate: coordinate
        )
    }
}
