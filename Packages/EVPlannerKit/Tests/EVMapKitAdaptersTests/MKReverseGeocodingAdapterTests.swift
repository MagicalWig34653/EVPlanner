import EVApplication
import EVCore
import Foundation
import Testing
@testable import EVMapKitAdapters

@Suite("MK reverse-geocoding adapter")
struct MKReverseGeocodingAdapterTests {
    private let berlin = Coordinate(latitude: 52.52, longitude: 13.405)

    @Test func resolvesCountryCodeThroughSource() async throws {
        let source = FakeReverseGeocodingSource(results: [.success(.init(isoCountryCode: "DE"))])
        let adapter = MKReverseGeocodingAdapter(source: source)

        let result = try await adapter.countryCode(at: berlin)

        #expect(result == ISOCountryCode(raw: "DE"))
        #expect(await source.calls == [berlin])
    }

    @Test func placemarkWithoutCountryIsSuccessfulNil() async throws {
        let source = FakeReverseGeocodingSource(results: [.success(.init(isoCountryCode: nil))])
        let adapter = MKReverseGeocodingAdapter(source: source)

        let result = try await adapter.countryCode(at: berlin)

        #expect(result == nil)
        #expect(await source.calls.count == 1)
    }

    @Test(arguments: [
        Coordinate(latitude: .nan, longitude: 0),
        Coordinate(latitude: 0, longitude: .infinity),
        Coordinate(latitude: 90.000_1, longitude: 0),
        Coordinate(latitude: 0, longitude: -180.000_1),
    ])
    func invalidCoordinateNeverCallsSource(_ coordinate: Coordinate) async {
        let source = FakeReverseGeocodingSource(results: [.success(.init(isoCountryCode: "DE"))])
        let adapter = MKReverseGeocodingAdapter(source: source)

        await #expect(throws: ReverseGeocodingError.invalidRequest("coordinate is invalid")) {
            try await adapter.countryCode(at: coordinate)
        }
        #expect(await source.calls.isEmpty)
    }

    @Test(arguments: [
        ReverseGeocodingError.invalidRequest("bad"),
        .noResult,
        .rateLimited,
        .transportFailure("offline"),
        .providerFailure("provider"),
    ])
    func preservesTypedErrors(_ expected: ReverseGeocodingError) async {
        let source = FakeReverseGeocodingSource(results: [.failure(expected)])
        let adapter = MKReverseGeocodingAdapter(source: source)

        await #expect(throws: expected) {
            try await adapter.countryCode(at: berlin)
        }
    }

    @Test(arguments: [
        (3, ReverseGeocodingError.rateLimited),
        (4, .noResult),
        (1, .providerFailure("MKError.1")),
    ])
    func mapsMapKitErrors(_ code: Int, _ expected: ReverseGeocodingError) async {
        let source = FakeReverseGeocodingSource(
            results: [.failure(NSError(domain: "MKErrorDomain", code: code))]
        )
        let adapter = MKReverseGeocodingAdapter(source: source)

        await #expect(throws: expected) {
            try await adapter.countryCode(at: berlin)
        }
    }

    @Test func mapsURLFailureToTransportFailure() async {
        let code = URLError.networkConnectionLost.rawValue
        let source = FakeReverseGeocodingSource(
            results: [.failure(NSError(domain: NSURLErrorDomain, code: code))]
        )
        let adapter = MKReverseGeocodingAdapter(source: source)

        await #expect(throws: ReverseGeocodingError.transportFailure("URLError.\(code)")) {
            try await adapter.countryCode(at: berlin)
        }
    }

    @Test func mapsUnknownFailureToProviderFailure() async {
        let source = FakeReverseGeocodingSource(
            results: [.failure(NSError(domain: "UnknownProvider", code: 42))]
        )
        let adapter = MKReverseGeocodingAdapter(source: source)

        await #expect(throws: ReverseGeocodingError.providerFailure("UnknownProvider.42")) {
            try await adapter.countryCode(at: berlin)
        }
    }

    @Test func mapsUserCancelledToCancellationError() async {
        let source = FakeReverseGeocodingSource(
            results: [.failure(NSError(domain: NSCocoaErrorDomain, code: NSUserCancelledError))]
        )
        let adapter = MKReverseGeocodingAdapter(source: source)

        await #expect(throws: CancellationError.self) {
            try await adapter.countryCode(at: berlin)
        }
    }

    @Test func alreadyCancelledTaskDoesNotSilentlySucceed() async {
        let source = FakeReverseGeocodingSource(results: [.success(.init(isoCountryCode: "DE"))])
        let adapter = MKReverseGeocodingAdapter(source: source)
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await adapter.countryCode(at: berlin)
        }

        await #expect(throws: CancellationError.self) {
            try await task.value
        }
        #expect(await source.calls.isEmpty)
    }
}

private actor FakeReverseGeocodingSource: ReverseGeocodingSource {
    private(set) var calls: [Coordinate] = []
    private var results: [Result<ReverseGeocodingDTO, Error>]

    init(results: [Result<ReverseGeocodingDTO, Error>]) {
        self.results = results
    }

    func reverseGeocode(_ coordinate: Coordinate) async throws -> ReverseGeocodingDTO {
        calls.append(coordinate)
        guard !results.isEmpty else {
            throw ReverseGeocodingError.providerFailure("FakeReverseGeocodingSource exhausted")
        }
        return try results.removeFirst().get()
    }
}
