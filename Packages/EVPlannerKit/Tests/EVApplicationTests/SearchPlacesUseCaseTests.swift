import EVCore
import EVDomain
import Foundation
import Testing
@testable import EVApplication

@Suite("SearchPlacesUseCase")
struct SearchPlacesUseCaseTests {
    @Test(arguments: ["", "  \n\t "])
    func emptyQueryReturnsEmptyWithoutCallingPort(_ query: String) async throws {
        let port = FakePlaceSearchPort(result: .failure(PlaceSearchError.providerFailure("must not be called")))
        let useCase = SearchPlacesUseCase(placeSearch: port)

        #expect(try await useCase.search(query: query).isEmpty)
        #expect(await port.calls.isEmpty)
    }

    @Test func nonemptyQueryDelegatesAndReturnsResultUnchanged() async throws {
        let coordinate = Coordinate(latitude: 52.52, longitude: 13.405)
        let expected = [PlaceSuggestion(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!,
            name: "Berlin",
            subtitle: "Germany",
            coordinate: coordinate
        )]
        let port = FakePlaceSearchPort(result: .success(expected))
        let useCase = SearchPlacesUseCase(placeSearch: port)

        let result = try await useCase.search(query: "  Berlin  ", near: coordinate, limit: 4)

        #expect(result == expected)
        #expect(await port.calls == [.init(query: "Berlin", near: coordinate, limit: 4)])
    }
}
