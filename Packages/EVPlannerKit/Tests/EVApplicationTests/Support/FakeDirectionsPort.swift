import EVCore
import EVDomain
import EVApplication

struct FakeDirectionsPort: DirectionsPort {
    var result: Result<[RouteCandidate], Error>

    func route(for request: RouteRequest) async throws -> [RouteCandidate] {
        try result.get()
    }
}
