import EVApplication
import EVCore
import Foundation

public struct CoreLocationAdapter: LocationPort {
    private let source: LocationSource

    public init() {
        self.init(source: makeDefaultLocationSource())
    }

    init(source: LocationSource) {
        self.source = source
    }

    public func currentCoordinate() async throws -> Coordinate {
        try Task.checkCancellation()

        do {
            return try await source.currentCoordinate()
        } catch {
            if error is CancellationError {
                throw error
            }
            if let locationError = error as? LocationError {
                throw locationError
            }
            throw mapLocationError(error)
        }
    }
}
