import EVApplication
import EVCore
@testable import EVMapKitAdapters

actor FakeRouteSource: RouteSource {
    struct Call: Sendable, Equatable {
        let query: RouteQuery
    }

    private(set) var calls: [Call] = []
    private var results: [Result<DirectionsResponseDTO, Error>]
    private var callIndex = 0

    init(results: [Result<DirectionsResponseDTO, Error>]) {
        self.results = results
    }

    func routes(for query: RouteQuery) async throws -> DirectionsResponseDTO {
        calls.append(Call(query: query))
        guard callIndex < results.count else {
            throw DirectionsError.providerFailure("FakeRouteSource exhausted")
        }
        defer { callIndex += 1 }
        return try results[callIndex].get()
    }
}
