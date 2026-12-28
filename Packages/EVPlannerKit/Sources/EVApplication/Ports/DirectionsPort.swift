import EVCore
import EVDomain

public protocol DirectionsPort: Sendable {
    func route(for request: RouteRequest) async throws -> [RouteCandidate]
}
