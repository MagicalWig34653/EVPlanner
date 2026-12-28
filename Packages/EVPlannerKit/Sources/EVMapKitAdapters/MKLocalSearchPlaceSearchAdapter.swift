import EVApplication
import EVCore
import EVDomain
import Foundation

/// A non-actor adapter because its source calls MapKit's nonisolated async API,
/// which returns a non-Sendable response. Under SE-0414 region-based isolation,
/// keeping this as a value type lets the source extract DTOs in the calling task's
/// region; actor isolation would require moving that response across regions and
/// causes a Swift 6 isolation error.
public struct MKLocalSearchPlaceSearchAdapter: PlaceSearchPort {
    private let source: PlaceSearchSource
    private let makeSuggestionID: @Sendable () -> UUID

    public init() {
        self.init(
            source: makeDefaultPlaceSearchSource(),
            makeSuggestionID: UUID.init
        )
    }

    init(
        source: PlaceSearchSource,
        makeSuggestionID: @escaping @Sendable () -> UUID = UUID.init
    ) {
        self.source = source
        self.makeSuggestionID = makeSuggestionID
    }

    public func search(
        query: String,
        near: Coordinate?,
        limit: Int
    ) async throws -> [PlaceSuggestion] {
        let normalizedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedQuery.isEmpty else {
            throw PlaceSearchError.invalidRequest("query must not be empty")
        }
        guard near?.isValid != false else {
            throw PlaceSearchError.invalidRequest("near has an invalid coordinate")
        }
        guard limit > 0 else {
            throw PlaceSearchError.invalidRequest("limit must be positive")
        }

        do {
            try Task.checkCancellation()
            let response = try await source.search(query: normalizedQuery, near: near)
            return try mapPlaceSearchResponse(
                response,
                limit: limit,
                makeSuggestionID: makeSuggestionID
            )
        } catch {
            if error is CancellationError {
                throw error
            }
            if let placeSearchError = error as? PlaceSearchError {
                throw placeSearchError
            }
            throw mapPlaceSearchError(error)
        }
    }
}
