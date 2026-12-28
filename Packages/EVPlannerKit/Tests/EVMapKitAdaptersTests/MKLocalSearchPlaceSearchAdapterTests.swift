import EVApplication
import EVCore
import Foundation
import Testing
@testable import EVMapKitAdapters

@Suite("MKLocalSearch place search adapter")
struct MKLocalSearchPlaceSearchAdapterTests {
    @Test(arguments: ["", "  \n\t "])
    func emptyQueryNeverCallsSource(_ query: String) async {
        let source = FakePlaceSearchSource(results: [.success(PlaceSearchFixtures.multipleItems)])
        let adapter = MKLocalSearchPlaceSearchAdapter(source: source)

        await #expect(throws: PlaceSearchError.invalidRequest("query must not be empty")) {
            try await adapter.search(query: query, near: nil, limit: 10)
        }
        #expect(await source.calls.isEmpty)
    }

    @Test func invalidNearCoordinateNeverCallsSource() async {
        let source = FakePlaceSearchSource(results: [.success(PlaceSearchFixtures.multipleItems)])
        let adapter = MKLocalSearchPlaceSearchAdapter(source: source)

        await #expect(throws: PlaceSearchError.invalidRequest("near has an invalid coordinate")) {
            try await adapter.search(
                query: "Berlin",
                near: Coordinate(latitude: .nan, longitude: 13.405),
                limit: 10
            )
        }
        #expect(await source.calls.isEmpty)
    }

    @Test(arguments: [0, -1])
    func nonpositiveLimitNeverCallsSource(_ limit: Int) async {
        let source = FakePlaceSearchSource(results: [.success(PlaceSearchFixtures.multipleItems)])
        let adapter = MKLocalSearchPlaceSearchAdapter(source: source)

        await #expect(throws: PlaceSearchError.invalidRequest("limit must be positive")) {
            try await adapter.search(query: "Berlin", near: nil, limit: limit)
        }
        #expect(await source.calls.isEmpty)
    }

    @Test func validRequestDelegatesNormalizedQueryAndCoordinate() async throws {
        let source = FakePlaceSearchSource(results: [.success(PlaceSearchFixtures.multipleItems)])
        let expectedID = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
        let adapter = MKLocalSearchPlaceSearchAdapter(source: source, makeSuggestionID: { expectedID })
        let near = Coordinate(latitude: 52.52, longitude: 13.405)

        let results = try await adapter.search(query: "  Berlin  ", near: near, limit: 1)
        let call = try #require(await source.calls.first)

        #expect(results.count == 1)
        #expect(call.query == "Berlin")
        #expect(call.near == near)
    }

    @Test func cancellationWhileSourceIsSuspendedPropagatesCancellationError() async {
        let source = FakePlaceSearchSource(results: [], suspendsUntilCancelled: true)
        let adapter = MKLocalSearchPlaceSearchAdapter(source: source)
        let task = Task {
            try await adapter.search(query: "Berlin", near: nil, limit: 10)
        }

        while await source.calls.isEmpty {
            await Task.yield()
        }
        task.cancel()

        do {
            _ = try await task.value
            Issue.record("Expected CancellationError")
        } catch is CancellationError {
            // Expected.
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
        #expect(await source.calls.count == 1)
    }
}
