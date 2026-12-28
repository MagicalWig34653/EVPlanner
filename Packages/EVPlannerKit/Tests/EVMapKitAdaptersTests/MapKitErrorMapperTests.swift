import EVApplication
import Foundation
import Testing
@testable import EVMapKitAdapters

@Suite("MapKit error mapper")
struct MapKitErrorMapperTests {
    @Test(arguments: [1, 2, 6])
    func providerMapKitErrors(_ code: Int) {
        let mapped = mapMapKitError(NSError(domain: "MKErrorDomain", code: code))
        guard case .providerFailure = mapped else {
            Issue.record("Expected providerFailure, got \(mapped)")
            return
        }
    }

    @Test(arguments: [
        (3, DirectionsError.rateLimited),
        (4, DirectionsError.locationNotRoutable),
        (5, DirectionsError.noRouteFound),
    ])
    func specificMapKitErrors(_ code: Int, _ expected: DirectionsError) {
        #expect(mapMapKitError(NSError(domain: "MKErrorDomain", code: code)) == expected)
    }

    @Test(arguments: [
        URLError.notConnectedToInternet.rawValue,
        URLError.timedOut.rawValue,
        URLError.networkConnectionLost.rawValue,
    ])
    func urlErrorsAreTransportFailures(_ code: Int) {
        let mapped = mapMapKitError(NSError(domain: NSURLErrorDomain, code: code))
        guard case .transportFailure = mapped else {
            Issue.record("Expected transportFailure, got \(mapped)")
            return
        }
    }

    @Test func unrelatedErrorIsProviderFailure() {
        let mapped = mapMapKitError(NSError(domain: "SomeOtherDomain", code: 999))
        guard case .providerFailure = mapped else {
            Issue.record("Expected providerFailure, got \(mapped)")
            return
        }
    }
}
