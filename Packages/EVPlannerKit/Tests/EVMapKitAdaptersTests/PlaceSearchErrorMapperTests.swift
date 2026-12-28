import EVApplication
import Foundation
import Testing
@testable import EVMapKitAdapters

@Suite("Place search error mapper")
struct PlaceSearchErrorMapperTests {
    @Test(arguments: [
        (1, PlaceSearchError.providerFailure("MKError.1")),
        (2, PlaceSearchError.providerFailure("MKError.2")),
        (3, PlaceSearchError.rateLimited),
        (4, PlaceSearchError.noResults),
        (5, PlaceSearchError.providerFailure("MKError.5")),
        (6, PlaceSearchError.invalidResponse("MKError.6")),
    ])
    func mapsEveryHandledMapKitError(_ code: Int, _ expected: PlaceSearchError) {
        #expect(mapPlaceSearchError(NSError(domain: "MKErrorDomain", code: code)) == expected)
    }

    @Test func mapsURLErrorToTransportFailure() {
        let code = URLError.timedOut.rawValue
        #expect(mapPlaceSearchError(NSError(domain: NSURLErrorDomain, code: code)) == .transportFailure("URLError.\(code)"))
    }

    @Test func mapsUnrecognizedDomainToProviderFailure() {
        #expect(mapPlaceSearchError(NSError(domain: "UnknownProvider", code: 42)) == .providerFailure("UnknownProvider.42"))
    }
}
