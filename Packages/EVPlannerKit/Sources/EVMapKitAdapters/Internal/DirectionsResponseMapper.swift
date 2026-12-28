import EVApplication
import EVCore
import EVDomain

func mapDirectionsResponse(
    _ dto: DirectionsResponseDTO,
    makeCandidateID: @Sendable () -> RouteCandidateID
) throws -> [RouteCandidate] {
    guard !dto.routes.isEmpty else {
        throw DirectionsError.noRouteFound
    }

    return try dto.routes.enumerated().map { index, route in
        guard route.coordinates.count >= 2 else {
            throw DirectionsError.invalidResponse("Route \(index) polyline has fewer than two coordinates")
        }
        guard route.distanceMeters.isFinite, route.distanceMeters > 0 else {
            throw DirectionsError.invalidResponse("Route \(index) distance is not finite and positive")
        }
        guard route.expectedTravelTimeSeconds.isFinite,
              route.expectedTravelTimeSeconds > 0 else {
            throw DirectionsError.invalidResponse("Route \(index) travel time is not finite and positive")
        }
        guard route.coordinates.allSatisfy(\.isValid) else {
            throw DirectionsError.invalidResponse("Route \(index) contains an invalid coordinate")
        }

        let skeleton = RouteSkeleton(
            polyline: Polyline(coordinates: route.coordinates),
            totalDistance: .meters(route.distanceMeters),
            expectedTravelTime: .seconds(route.expectedTravelTimeSeconds),
            steps: route.steps.map { step in
                RouteSkeleton.Step(
                    polyline: Polyline(coordinates: step.coordinates),
                    distance: .meters(step.distanceMeters)
                )
            }
        )

        return RouteCandidate(
            id: makeCandidateID(),
            polyline: skeleton.polyline,
            segments: RouteSegmentizer.segments(for: skeleton),
            expectedTravelTime: skeleton.expectedTravelTime,
            // MapKit's expectedTravelTime is traffic-aware by default.
            trafficAware: true
        )
    }
}
