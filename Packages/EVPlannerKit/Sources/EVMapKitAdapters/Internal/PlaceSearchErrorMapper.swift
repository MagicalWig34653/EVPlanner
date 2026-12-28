import EVApplication
import Foundation

private enum PlaceSearchMapKitErrorCode: Int {
    case unknown = 1
    case serverFailure = 2
    case loadingThrottled = 3
    case placemarkNotFound = 4
    case directionsNotFound = 5
    case decodingFailed = 6
}

func mapPlaceSearchError(_ error: Error) -> PlaceSearchError {
    let nsError = error as NSError

    if nsError.domain == "MKErrorDomain",
       let code = PlaceSearchMapKitErrorCode(rawValue: nsError.code) {
        switch code {
        case .placemarkNotFound:
            return .noResults
        case .loadingThrottled:
            return .rateLimited
        case .decodingFailed:
            return .invalidResponse("MKError.\(code.rawValue)")
        case .serverFailure, .directionsNotFound, .unknown:
            return .providerFailure("MKError.\(code.rawValue)")
        }
    }

    if nsError.domain == NSURLErrorDomain {
        return .transportFailure("URLError.\(nsError.code)")
    }

    return .providerFailure("\(nsError.domain).\(nsError.code)")
}
