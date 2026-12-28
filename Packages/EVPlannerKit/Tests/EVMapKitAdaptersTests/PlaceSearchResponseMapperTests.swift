import EVApplication
import EVCore
import Foundation
import Testing
@testable import EVMapKitAdapters

@Suite("Place search response mapper")
struct PlaceSearchResponseMapperTests {
    @Test func mapsMultipleItemsAndNormalizesText() throws {
        let ids = UUIDSequence([uuid(1), uuid(2), uuid(3)])

        let suggestions = try mapPlaceSearchResponse(
            PlaceSearchFixtures.multipleItems,
            limit: 10,
            makeSuggestionID: { ids.next() }
        )

        #expect(suggestions.map(\.id) == [uuid(1), uuid(2), uuid(3)])
        #expect(suggestions.map(\.name) == ["Berlin Central Station", "Brandenburg Gate", "Museum Island"])
        #expect(suggestions.map(\.subtitle) == ["Europaplatz 1", nil, nil])
        #expect(suggestions[0].coordinate == Coordinate(latitude: 52.525_084, longitude: 13.369_402))
    }

    @Test(arguments: [nil, "", "  \n\t "])
    func missingOrBlankNameThrowsInvalidResponse(_ name: String?) {
        let response = PlaceSearchResponseDTO(items: [
            PlaceItemDTO(name: name, subtitle: nil, latitude: 52.52, longitude: 13.405),
        ])
        expectInvalidResponse(response)
    }

    @Test(arguments: [
        (91.0, 13.405),
        (52.52, 181.0),
        (Double.nan, 13.405),
    ])
    func invalidCoordinateThrowsInvalidResponse(_ latitude: Double, _ longitude: Double) {
        let response = PlaceSearchResponseDTO(items: [
            PlaceItemDTO(name: "Invalid", subtitle: nil, latitude: latitude, longitude: longitude),
        ])
        expectInvalidResponse(response)
    }

    @Test func limitTruncatesResults() throws {
        let suggestions = try mapPlaceSearchResponse(
            PlaceSearchFixtures.multipleItems,
            limit: 2,
            makeSuggestionID: { uuid(1) }
        )
        #expect(suggestions.count == 2)
        #expect(suggestions.map(\.name) == ["Berlin Central Station", "Brandenburg Gate"])
    }

    @Test func emptyItemsThrowsNoResults() {
        #expect(throws: PlaceSearchError.noResults) {
            try mapPlaceSearchResponse(PlaceSearchFixtures.empty, limit: 10, makeSuggestionID: { uuid(1) })
        }
    }

    private func expectInvalidResponse(_ response: PlaceSearchResponseDTO) {
        do {
            _ = try mapPlaceSearchResponse(response, limit: 10, makeSuggestionID: { uuid(1) })
            Issue.record("Expected invalidResponse")
        } catch PlaceSearchError.invalidResponse {
            // Expected; diagnostic text is intentionally not contractual.
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
    }
}

private func uuid(_ value: UInt8) -> UUID {
    UUID(uuid: (value, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0))
}

private final class UUIDSequence: @unchecked Sendable {
    private let lock = NSLock()
    private let ids: [UUID]
    private var index = 0

    init(_ ids: [UUID]) {
        self.ids = ids
    }

    func next() -> UUID {
        lock.withLock {
            defer { index += 1 }
            return ids[index]
        }
    }
}
