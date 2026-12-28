import Foundation
import EVCore
import EVDomain

public struct SearchPlacesUseCase: Sendable {
    private let placeSearch: PlaceSearchPort

    public init(placeSearch: PlaceSearchPort) {
        self.placeSearch = placeSearch
    }

    public func search(
        query: String,
        near: Coordinate? = nil,
        limit: Int = 10
    ) async throws -> [PlaceSuggestion] {
        let normalizedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedQuery.isEmpty else { return [] }

        return try await placeSearch.search(query: normalizedQuery, near: near, limit: limit)
    }
}
