import CoreLocation
import EVCore
import Foundation
import MapKit

func makeDefaultRouteSource() -> any RouteSource {
    MKDirectionsRouteSource()
}

private struct MKDirectionsRouteSource: RouteSource {
    // MKDirections.calculate() is nonisolated and returns a non-Sendable response.
    // Calling it here crosses no isolation boundary under SE-0414 region-based
    // isolation. Actor isolation would move that response into the actor's region
    // and is a Swift 6 error: do not make this an actor.
    func routes(for query: RouteQuery) async throws -> DirectionsResponseDTO {
        try Task.checkCancellation()

        let request = MKDirections.Request()
        request.source = makeMapItem(coordinate: query.origin)
        request.destination = makeMapItem(coordinate: query.destination)
        request.departureDate = query.departureDate
        request.transportType = .automobile
        request.requestsAlternateRoutes = query.requestsAlternateRoutes
        // `NavigationPreferences.avoidsTolls`/`.avoidsHighways`, passed
        // through unchanged from `RouteRequest`. There is no ferry
        // equivalent on `MKDirections.Request` (verified against the
        // installed MapKit headers) — that preference is not offered at all
        // rather than accepted here and silently ignored.
        request.tollPreference = query.avoidsTolls ? .avoid : .any
        request.highwayPreference = query.avoidsHighways ? .avoid : .any

        // Task cancellation does not automatically call MKDirections.cancel().
        // Synchronization.Mutex was tried first, but Swift 6 region isolation
        // rejects storing task-isolated MKDirections in its inout state. This
        // narrow @unchecked Sendable exception is deliberate: all box state is
        // lock-guarded, and concurrent cancel() during calculate() is MapKit's
        // documented, supported cancellation mechanism.
        let cancellation = CancellableDirections()

        return try await withTaskCancellationHandler {
            let directions = MKDirections(request: request)
            guard cancellation.adopt(directions) else {
                throw CancellationError()
            }

            defer {
                cancellation.clear()
            }

            let response = try await directions.calculate()

            // SDK facts verified against the installed headers: MKDirectionsResponse,
            // MKRoute, and MKRoute.Step have no usable construction/serialization
            // surface and readonly properties. Extract them immediately; none crosses
            // this file boundary. MKPolyline, by contrast, is publicly constructible
            // with init(coordinates:count:), though this adapter only extracts it.
            // Requests expose only source/destination plus departure date, transport
            // type, and alternate-route preference--there is no waypoint API.
            return DirectionsResponseDTO(routes: response.routes.map(makeRouteDTO))
        } onCancel: {
            cancellation.cancel()
        }
    }
}

private final class CancellableDirections: @unchecked Sendable {
    private let lock = NSLock()
    private var directions: MKDirections?
    private var isCancelled = false

    func adopt(_ directions: MKDirections) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard !isCancelled else {
            directions.cancel()
            return false
        }
        self.directions = directions
        return true
    }

    func cancel() {
        lock.lock()
        defer { lock.unlock() }
        isCancelled = true
        directions?.cancel()
    }

    func clear() {
        lock.lock()
        defer { lock.unlock() }
        directions = nil
    }
}

private func makeRouteDTO(_ route: MKRoute) -> RouteDTO {
    RouteDTO(
        name: route.name,
        distanceMeters: route.distance,
        expectedTravelTimeSeconds: route.expectedTravelTime,
        hasHighways: route.hasHighways,
        hasTolls: route.hasTolls,
        advisoryNotices: route.advisoryNotices,
        coordinates: route.polyline.coordinates,
        steps: route.steps.map(makeStepDTO)
    )
}

private func makeStepDTO(_ step: MKRoute.Step) -> StepDTO {
    // SDK fact: a step exposes distance, polyline, instructions, optional notice,
    // and transportType; it has no per-step time, speed, or road class.
    StepDTO(
        instructions: step.instructions,
        notice: step.notice,
        distanceMeters: step.distance,
        coordinates: step.polyline.coordinates
    )
}
