import EVCore

struct DirectionsResponseDTO: Sendable, Codable, Hashable {
    var routes: [RouteDTO]
}

struct RouteDTO: Sendable, Codable, Hashable {
    var name: String
    var distanceMeters: Double
    var expectedTravelTimeSeconds: Double
    var hasHighways: Bool
    var hasTolls: Bool
    var advisoryNotices: [String]
    var coordinates: [Coordinate]
    var steps: [StepDTO]
}

struct StepDTO: Sendable, Codable, Hashable {
    var instructions: String
    var notice: String?
    var distanceMeters: Double
    var coordinates: [Coordinate]
}
