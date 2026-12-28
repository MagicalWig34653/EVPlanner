import EVCore
import Foundation
import MapKit

func makeDefaultPlaceSearchSource() -> any PlaceSearchSource {
    MKLocalSearchPlaceSearchSource()
}

private struct MKLocalSearchPlaceSearchSource: PlaceSearchSource {
    // MKLocalSearch.start() is nonisolated and returns a non-Sendable response.
    // Calling it here crosses no isolation boundary under SE-0414 region-based
    // isolation. Actor isolation would move that response into the actor's region
    // and is a Swift 6 error: do not make this an actor.
    func search(query: String, near: Coordinate?) async throws -> PlaceSearchResponseDTO {
        try Task.checkCancellation()

        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = query
        if let near {
            request.region = MKCoordinateRegion(
                center: near.locationCoordinate,
                latitudinalMeters: 50_000,
                longitudinalMeters: 50_000
            )
        }

        // Task cancellation does not automatically call MKLocalSearch.cancel().
        // Synchronization.Mutex was tried for the analogous directions adapter,
        // but Swift 6 region isolation rejects storing the task-isolated framework
        // request in its inout state. This narrow @unchecked Sendable exception is
        // deliberate: all box state is lock-guarded, and concurrent cancel() during
        // start() is MapKit's documented, supported cancellation mechanism.
        let cancellation = CancellableLocalSearch()

        return try await withTaskCancellationHandler {
            let search = MKLocalSearch(request: request)
            guard cancellation.adopt(search) else {
                throw CancellationError()
            }

            defer {
                cancellation.clear()
            }

            let response = try await search.start()

            // SDK headers confirm MKLocalSearch.Response has readonly results and no
            // public initializer. MKMapItem is NSSecureCoding but not Codable, and
            // its result metadata is framework-owned. Extract plain values now so no
            // MapKit result object crosses this file boundary.
            return PlaceSearchResponseDTO(items: response.mapItems.map(makePlaceItemDTO))
        } onCancel: {
            cancellation.cancel()
        }
    }
}

private final class CancellableLocalSearch: @unchecked Sendable {
    private let lock = NSLock()
    private var search: MKLocalSearch?
    private var isCancelled = false

    func adopt(_ search: MKLocalSearch) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard !isCancelled else {
            search.cancel()
            return false
        }
        self.search = search
        return true
    }

    func cancel() {
        lock.lock()
        defer { lock.unlock() }
        isCancelled = true
        search?.cancel()
    }

    func clear() {
        lock.lock()
        defer { lock.unlock() }
        search = nil
    }
}

private func makePlaceItemDTO(_ item: MKMapItem) -> PlaceItemDTO {
    let details = placeDetails(item)
    return PlaceItemDTO(
        name: item.name,
        subtitle: details.subtitle,
        latitude: details.latitude,
        longitude: details.longitude
    )
}

// ADR-0025 raised the deployment floor to iOS/macOS 26, so `addressRepresentations`/
// `location` (26+) apply unconditionally — no `#available` branch or deprecated
// `item.placemark` fallback is needed anymore.
private func placeDetails(_ item: MKMapItem) -> (subtitle: String?, latitude: Double, longitude: Double) {
    (
        item.addressRepresentations?.fullAddress(includingRegion: false, singleLine: true),
        item.location.coordinate.latitude,
        item.location.coordinate.longitude
    )
}
