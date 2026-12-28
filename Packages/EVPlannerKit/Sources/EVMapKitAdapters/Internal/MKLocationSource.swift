import CoreLocation
import EVApplication
import EVCore
import Foundation

func makeDefaultLocationSource() -> any LocationSource {
    MKLocationSource()
}

/// Wraps `CLLocationUpdate.liveUpdates()` (iOS 17+/macOS 14+, well within this
/// project's iOS 26/macOS 26 minimum per ADR-0025) rather than the older
/// `CLLocationManagerDelegate` pattern: it is a plain `AsyncSequence`, so no
/// delegate/continuation bridge (compare `MKReverseGeocodingSource`'s
/// `CancellableGeocoder`, needed only because `CLGeocoder` predates
/// structured concurrency) and no manual authorization-state tracking — each
/// `CLLocationUpdate` already reports `authorizationDenied`/
/// `authorizationRestricted` for the current app state.
private struct MKLocationSource: LocationSource {
    func currentCoordinate() async throws -> Coordinate {
        try Task.checkCancellation()

        // `CLLocationUpdate.liveUpdates()` triggers the system authorization
        // prompt itself when authorization is `.notDetermined`, provided
        // `NSLocationWhenInUseUsageDescription` is present in the app's
        // Info.plist — no separate `CLLocationManager.
        // requestWhenInUseAuthorization()` call is needed first.
        do {
            for try await update in CLLocationUpdate.liveUpdates() {
                try Task.checkCancellation()

                if update.authorizationDenied {
                    throw LocationError.authorizationDenied
                }
                if update.authorizationRestricted {
                    throw LocationError.authorizationRestricted
                }
                if let location = update.location {
                    guard location.horizontalAccuracy >= 0 else { continue }
                    let coordinate = Coordinate(
                        latitude: location.coordinate.latitude,
                        longitude: location.coordinate.longitude
                    )
                    guard coordinate.isValid else { continue }
                    return coordinate
                }
            }
            throw LocationError.locationUnavailable
        } catch let error as LocationError {
            throw error
        } catch {
            throw mapLocationError(error)
        }
    }
}

func mapLocationError(_ error: Error) -> Error {
    if error is CancellationError {
        return error
    }
    if let locationError = error as? LocationError {
        return locationError
    }

    let nsError = error as NSError
    if nsError.domain == kCLErrorDomain, let code = CLError.Code(rawValue: nsError.code) {
        switch code {
        case .denied:
            return LocationError.authorizationDenied
        case .locationUnknown:
            return LocationError.locationUnavailable
        case .network:
            return LocationError.transportFailure("CLError.\(code.rawValue)")
        default:
            return LocationError.transportFailure("CLError.\(code.rawValue)")
        }
    }
    if nsError.domain == NSURLErrorDomain {
        return LocationError.transportFailure("URLError.\(nsError.code)")
    }
    return LocationError.transportFailure("\(nsError.domain).\(nsError.code)")
}
