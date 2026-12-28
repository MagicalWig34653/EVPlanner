import EVCore

public struct RouteSkeleton: Sendable, Codable, Hashable {
    public struct Step: Sendable, Codable, Hashable {
        public let polyline: Polyline
        public let distance: Distance

        public init(polyline: Polyline, distance: Distance) {
            self.polyline = polyline
            self.distance = distance
        }
    }

    public let polyline: Polyline
    public let totalDistance: Distance
    public let expectedTravelTime: Duration
    public let steps: [Step]

    public init(
        polyline: Polyline,
        totalDistance: Distance,
        expectedTravelTime: Duration,
        steps: [Step]
    ) {
        self.polyline = polyline
        self.totalDistance = totalDistance
        self.expectedTravelTime = expectedTravelTime
        self.steps = steps
    }
}
