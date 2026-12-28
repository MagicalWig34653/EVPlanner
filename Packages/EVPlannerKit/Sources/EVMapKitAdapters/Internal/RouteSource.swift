import EVCore
import Foundation

struct RouteQuery: Sendable, Hashable {
    var origin: Coordinate
    var destination: Coordinate
    var departureDate: Date
    var requestsAlternateRoutes: Bool
    var avoidsTolls: Bool = false
    var avoidsHighways: Bool = false
}

protocol RouteSource: Sendable {
    func routes(for query: RouteQuery) async throws -> DirectionsResponseDTO
}
