import EVApplication
import EVCore
@testable import EVMapKitAdapters

actor FakePlaceSearchSource: PlaceSearchSource {
    struct Call: Sendable {
        let query: String
        let near: Coordinate?
    }

    private(set) var calls: [Call] = []
    private var results: [Result<PlaceSearchResponseDTO, Error>]
    private var callIndex = 0
    private let suspendsUntilCancelled: Bool

    init(
        results: [Result<PlaceSearchResponseDTO, Error>],
        suspendsUntilCancelled: Bool = false
    ) {
        self.results = results
        self.suspendsUntilCancelled = suspendsUntilCancelled
    }

    func search(query: String, near: Coordinate?) async throws -> PlaceSearchResponseDTO {
        calls.append(Call(query: query, near: near))
        if suspendsUntilCancelled {
            try await Task.sleep(for: .seconds(3_600))
        }
        guard callIndex < results.count else {
            throw PlaceSearchError.providerFailure("FakePlaceSearchSource exhausted")
        }
        defer { callIndex += 1 }
        return try results[callIndex].get()
    }
}
