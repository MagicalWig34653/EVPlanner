import EVCore

public struct RouteCandidate: Sendable, Codable, Hashable, Identifiable {
    public let id: RouteCandidateID
    public let polyline: Polyline
    public let segments: [RouteSegment]
    public let expectedTravelTime: Duration
    public let trafficAware: Bool

    public init(
        id: RouteCandidateID = RouteCandidateID(),
        polyline: Polyline,
        segments: [RouteSegment],
        expectedTravelTime: Duration,
        trafficAware: Bool
    ) {
        self.id = id
        self.polyline = polyline
        self.segments = segments
        self.expectedTravelTime = expectedTravelTime
        self.trafficAware = trafficAware
    }
}
