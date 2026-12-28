import EVApplication
import EVCore
import EVDomain

actor FakePlaceSearchPort: PlaceSearchPort {
    struct Call: Sendable, Equatable {
        let query: String
        let near: Coordinate?
        let limit: Int
    }

    private(set) var calls: [Call] = []
    private let result: Result<[PlaceSuggestion], Error>

    init(result: Result<[PlaceSuggestion], Error>) {
        self.result = result
    }

    func search(query: String, near: Coordinate?, limit: Int) async throws -> [PlaceSuggestion] {
        calls.append(Call(query: query, near: near, limit: limit))
        return try result.get()
    }
}
