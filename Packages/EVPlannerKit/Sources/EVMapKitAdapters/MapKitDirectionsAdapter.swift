import EVApplication
import EVCore
import EVDomain

public struct MapKitDirectionsAdapter: DirectionsPort {
    private let routeSource: RouteSource
    private let makeCandidateID: @Sendable () -> RouteCandidateID

    public init() {
        self.init(
            routeSource: makeDefaultRouteSource(),
            makeCandidateID: RouteCandidateID.init
        )
    }

    init(
        routeSource: RouteSource,
        makeCandidateID: @escaping @Sendable () -> RouteCandidateID = RouteCandidateID.init
    ) {
        self.routeSource = routeSource
        self.makeCandidateID = makeCandidateID
    }

    public func route(for request: RouteRequest) async throws -> [RouteCandidate] {
        let stops = [request.origin] + request.waypoints + [request.destination]

        // Rejected before any MapKit call — a Codex review found an invalid
        // coordinate (non-finite or out-of-range latitude/longitude) was
        // previously passed straight into CLLocation/MKDirections.Request.
        guard stops.allSatisfy({ $0.coordinate.isValid }) else {
            throw DirectionsError.invalidRequest("origin, a waypoint, or the destination has an invalid coordinate")
        }

        do {
            if stops.count == 2 {
                try Task.checkCancellation()
                let response = try await routeSource.routes(
                    for: RouteQuery(
                        origin: stops[0].coordinate,
                        destination: stops[1].coordinate,
                        departureDate: request.departureDate,
                        requestsAlternateRoutes: true,
                        avoidsTolls: request.avoidsTolls,
                        avoidsHighways: request.avoidsHighways
                    )
                )
                return try mapDirectionsResponse(response, makeCandidateID: makeCandidateID)
            }

            var legCandidates: [RouteCandidate] = []
            legCandidates.reserveCapacity(stops.count - 1)

            // MKDirections.Request has no intermediate-stops API, so waypoint
            // routes are decomposed into sequential legs. Alternates are disabled:
            // independent alternatives cannot be defensibly matched across legs.
            for index in 0..<(stops.count - 1) {
                try Task.checkCancellation()
                let response = try await routeSource.routes(
                    for: RouteQuery(
                        origin: stops[index].coordinate,
                        destination: stops[index + 1].coordinate,
                        departureDate: request.departureDate,
                        requestsAlternateRoutes: false,
                        avoidsTolls: request.avoidsTolls,
                        avoidsHighways: request.avoidsHighways
                    )
                )
                let candidates = try mapDirectionsResponse(
                    response,
                    makeCandidateID: makeCandidateID
                )
                legCandidates.append(candidates[0])
            }

            return [RouteCandidate(
                id: makeCandidateID(),
                polyline: Polyline(
                    coordinates: legCandidates.flatMap(\.polyline.coordinates)
                ),
                segments: legCandidates.flatMap(\.segments),
                expectedTravelTime: legCandidates.reduce(.zero) {
                    $0 + $1.expectedTravelTime
                },
                // Each MapKit leg's expectedTravelTime is traffic-aware by default.
                trafficAware: legCandidates.contains(where: \.trafficAware)
            )]
        } catch {
            if error is CancellationError {
                throw error
            }
            if let directionsError = error as? DirectionsError {
                throw directionsError
            }
            throw mapMapKitError(error)
        }
    }
}
