import CoreLocation
import EVApplication
import EVCore
import Foundation
import MapKit

func makeDefaultReverseGeocodingSource() -> any ReverseGeocodingSource {
    MKReverseGeocodingSource()
}

/// `CLGeocoder` is deprecated as of iOS/macOS 26 in favor of
/// `MKReverseGeocodingRequest` (ADR-0025 raised this project's floor to
/// exactly that OS pair), so this adapter is built on the replacement
/// directly rather than carrying a deprecated-but-still-supported path.
private struct MKReverseGeocodingSource: ReverseGeocodingSource {
    func reverseGeocode(_ coordinate: Coordinate) async throws -> ReverseGeocodingDTO {
        try Task.checkCancellation()

        let cancellation = CancellableReverseGeocodingRequest()

        return try await withTaskCancellationHandler {
            do {
                return try await Self.performReverseGeocode(coordinate, cancellation: cancellation)
            } catch {
                throw mapReverseGeocodingError(error)
            }
        } onCancel: {
            cancellation.cancel()
        }
    }

    /// `MKReverseGeocodingRequest` and `MKMapItem` are not `Sendable`, and
    /// `MKReverseGeocodingRequest.mapItems` is `NS_SWIFT_UI_ACTOR`
    /// (`@MainActor`-isolated), so request construction, awaiting
    /// `mapItems`, and extracting the one `Sendable` value this adapter
    /// needs all happen together on the main actor — only the resulting
    /// `ReverseGeocodingDTO` crosses back to the caller's isolation. No
    /// MapKit result object crosses the DTO seam.
    @MainActor
    private static func performReverseGeocode(
        _ coordinate: Coordinate,
        cancellation: CancellableReverseGeocodingRequest
    ) async throws -> ReverseGeocodingDTO {
        guard let request = MKReverseGeocodingRequest(
            location: CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        ) else {
            throw ReverseGeocodingError.invalidRequest("coordinate could not construct a reverse-geocoding request")
        }
        guard cancellation.adopt(request) else {
            throw CancellationError()
        }
        defer {
            cancellation.clear()
        }

        let mapItems = try await request.mapItems
        guard let mapItem = mapItems.first else {
            throw ReverseGeocodingError.noResult
        }

        // `MKAddressRepresentations.region` is a `Locale.Region?`, not a raw
        // string — its `.identifier` is the ISO region code (e.g. "DE").
        return ReverseGeocodingDTO(isoCountryCode: mapItem.addressRepresentations?.region?.identifier)
    }
}

private final class CancellableReverseGeocodingRequest: @unchecked Sendable {
    private let lock = NSLock()
    private var request: MKReverseGeocodingRequest?
    private var isCancelled = false

    func adopt(_ request: MKReverseGeocodingRequest) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard !isCancelled else {
            request.cancel()
            return false
        }
        self.request = request
        return true
    }

    func cancel() {
        lock.lock()
        defer { lock.unlock() }
        isCancelled = true
        request?.cancel()
    }

    func clear() {
        lock.lock()
        defer { lock.unlock() }
        request = nil
    }
}

func mapReverseGeocodingError(_ error: Error) -> Error {
    if error is CancellationError {
        return error
    }
    if let reverseGeocodingError = error as? ReverseGeocodingError {
        return reverseGeocodingError
    }

    let nsError = error as NSError
    if nsError.domain == "MKErrorDomain" {
        switch nsError.code {
        case 3: // MKErrorLoadingThrottled
            return ReverseGeocodingError.rateLimited
        case 4: // MKErrorPlacemarkNotFound
            return ReverseGeocodingError.noResult
        default:
            return ReverseGeocodingError.providerFailure("MKError.\(nsError.code)")
        }
    }
    if nsError.domain == NSCocoaErrorDomain, nsError.code == NSUserCancelledError {
        return CancellationError()
    }
    if nsError.domain == NSURLErrorDomain {
        return ReverseGeocodingError.transportFailure("URLError.\(nsError.code)")
    }
    return ReverseGeocodingError.providerFailure("\(nsError.domain).\(nsError.code)")
}
