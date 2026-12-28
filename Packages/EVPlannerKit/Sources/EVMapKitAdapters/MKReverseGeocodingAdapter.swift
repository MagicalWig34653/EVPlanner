import EVApplication
import EVCore
import Foundation

public struct MKReverseGeocodingAdapter: ReverseGeocodingPort {
    private let source: ReverseGeocodingSource

    public init() {
        self.init(source: makeDefaultReverseGeocodingSource())
    }

    init(source: ReverseGeocodingSource) {
        self.source = source
    }

    public func countryCode(at coordinate: Coordinate) async throws -> ISOCountryCode? {
        guard coordinate.isValid else {
            throw ReverseGeocodingError.invalidRequest("coordinate is invalid")
        }

        do {
            try Task.checkCancellation()
            let response = try await source.reverseGeocode(coordinate)
            return response.isoCountryCode.map(ISOCountryCode.init(raw:))
        } catch {
            if error is CancellationError {
                throw error
            }
            if let reverseGeocodingError = error as? ReverseGeocodingError {
                throw reverseGeocodingError
            }
            throw mapReverseGeocodingError(error)
        }
    }
}
