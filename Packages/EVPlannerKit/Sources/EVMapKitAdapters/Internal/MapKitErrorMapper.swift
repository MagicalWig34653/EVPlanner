import EVApplication
import Foundation

private enum MapKitErrorCode: Int {
    case unknown = 1
    case serverFailure = 2
    case loadingThrottled = 3
    case placemarkNotFound = 4
    case directionsNotFound = 5
    case decodingFailed = 6
}

func mapMapKitError(_ error: Error) -> DirectionsError {
    let nsError = error as NSError

    if nsError.domain == "MKErrorDomain",
       let code = MapKitErrorCode(rawValue: nsError.code) {
        switch code {
        case .directionsNotFound:
            return .noRouteFound
        case .placemarkNotFound:
            return .locationNotRoutable
        case .loadingThrottled:
            return .rateLimited
        case .serverFailure, .decodingFailed, .unknown:
            return .providerFailure("MKError.\(code.rawValue)")
        }
    }

    if nsError.domain == NSURLErrorDomain {
        return .transportFailure("URLError.\(nsError.code)")
    }

    return .providerFailure("\(nsError.domain).\(nsError.code)")
}
