import EVApplication
import EVCore
import EVDomain
import Foundation
import Testing
@testable import EVChargingAPIClient

@Suite("GoingElectric client")
struct GoingElectricClientTests {
    private let endpoint = URL(string: "https://api.goingelectric.de/chargepoints/")!
    private let key = "test-key-not-real"
    private let coordinate = Coordinate(latitude: 48.1351, longitude: 11.5820)

    @Test func missingAndEmptyKeysNeverAttemptARequest() async {
        for secrets: any SecretProviding in [ThrowingSecretProvider(), FakeSecretProvider(key: "  \n ")] {
            let transport = FakeHTTPTransport(responses: [])
            let client = GoingElectricClient(transport: transport, secrets: secrets, clock: MutableFakeClock(now: .distantPast))
            await expectError(.missingAPIKey, key: key) { try await client.stations(nearby: coordinate, radius: .kilometers(5), connectors: []) }
            #expect(await transport.capturedRequests.isEmpty)
        }
    }

    @Test func invalidCoordinateOrRadiusNeverAttemptsARequest() async {
        let invalidCoordinate = Coordinate(latitude: 91, longitude: .nan)
        let cases: [(Coordinate, Distance)] = [
            (invalidCoordinate, .kilometers(5)),
            (coordinate, .meters(0)),
            (coordinate, .meters(-1)),
            (coordinate, .meters(.infinity)),
            (coordinate, .meters(.nan)),
            // Regression for a Codex stop-hook finding: finite but
            // astronomically large radii previously reached
            // Int(ceil(radius.kilometers)), which traps once the value
            // exceeds Int's representable range.
            (coordinate, .meters(1e30)),
            (coordinate, .meters(.greatestFiniteMagnitude)),
        ]
        for (testCoordinate, radius) in cases {
            let transport = FakeHTTPTransport(responses: [])
            let client = makeClient(transport)
            await expectCase(key: key, operation: {
                try await client.stations(nearby: testCoordinate, radius: radius, connectors: [])
            }) {
                if case .invalidRequest = $0 { true } else { false }
            }
            #expect(await transport.capturedRequests.isEmpty)
        }
    }

    @Test func successMapsStationsAndBuildsStructuredQuery() async throws {
        let transport = FakeHTTPTransport(responses: [.success((GoingElectricFixtures.wrapped, httpResponse(url: endpoint, statusCode: 200)))])
        let client = makeClient(transport)
        let stations = try await client.stations(nearby: coordinate, radius: .kilometers(5.2), connectors: [.type2])
        #expect(stations.count == 2)
        let request = try #require(await transport.capturedRequests.first)
        let requestURL = try #require(request.url)
        let items = try #require(URLComponents(url: requestURL, resolvingAgainstBaseURL: false)?.queryItems)
        let query: [String: String] = Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value ?? "") })
        #expect(query["key"] == key)
        #expect(query["lat"] == String(coordinate.latitude))
        #expect(query["lng"] == String(coordinate.longitude))
        #expect(query["radius"] == "6")
        #expect(query["plugs"] == "Typ2")
    }

    @Test func plugsIsOmittedWhenEmptyOrEntirelyUnsupported() async throws {
        for connectors: [ConnectorType] in [[], [.nacs]] {
            let transport = FakeHTTPTransport(responses: [.success((GoingElectricFixtures.wrapped, httpResponse(url: endpoint, statusCode: 200)))])
            _ = try await makeClient(transport).stations(nearby: coordinate, radius: .kilometers(1), connectors: connectors)
            let request = try #require(await transport.capturedRequests.first)
            let names = request.url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false) }?.queryItems?.map(\.name) ?? []
            #expect(!names.contains("plugs"))
        }
    }

    @Test func mixedConnectorFilterIncludesOnlyProviderMappings() async throws {
        let transport = FakeHTTPTransport(responses: [.success((GoingElectricFixtures.wrapped, httpResponse(url: endpoint, statusCode: 200)))])
        _ = try await makeClient(transport).stations(nearby: coordinate, radius: .kilometers(1), connectors: [.ccs, .type2, .nacs, .chademo])
        let request = try #require(await transport.capturedRequests.first)
        let plugs = request.url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false) }?.queryItems?.first { $0.name == "plugs" }?.value
        #expect(plugs == "CCS,Typ2,CHAdeMO")
    }

    @Test func nonSuccessResponseIsClassifiedWithoutLeakingSecret() async {
        let transport = FakeHTTPTransport(responses: [.success((Data("denied".utf8), httpResponse(url: endpoint, statusCode: 401)))])
        await expectCase(key: key, operation: { try await makeClient(transport).stations(nearby: coordinate, radius: .kilometers(1), connectors: []) }) {
            if case .credentialRejected = $0 { true } else { false }
        }
    }

    @Test func urlErrorBecomesTransportFailureWithoutLeakingSecret() async {
        let transport = FakeHTTPTransport(responses: [.failure(URLError(.notConnectedToInternet))])
        await expectCase(key: key, operation: { try await makeClient(transport).stations(nearby: coordinate, radius: .kilometers(1), connectors: []) }) {
            if case .transportFailure = $0 { true } else { false }
        }
    }

    @Test func malformedSuccessBecomesMalformedResponseWithoutLeakingSecret() async {
        let transport = FakeHTTPTransport(responses: [.success((GoingElectricFixtures.malformed, httpResponse(url: endpoint, statusCode: 200)))])
        await expectCase(key: key, operation: { try await makeClient(transport).stations(nearby: coordinate, radius: .kilometers(1), connectors: []) }) {
            if case .malformedResponse = $0 { true } else { false }
        }
    }

    @Test func bareArrayResponseDecodes() async throws {
        let transport = FakeHTTPTransport(responses: [.success((GoingElectricFixtures.bareArray, httpResponse(url: endpoint, statusCode: 200)))])
        let stations = try await makeClient(transport).stations(nearby: coordinate, radius: .kilometers(1), connectors: [])
        #expect(stations.first?.observations.first?.upstreamStationID == "999000003")
    }

    @Test func singleStationLookupReportsMissingEndpointWithoutLeakingSecret() async {
        let transport = FakeHTTPTransport(responses: [])
        await expectCase(key: key, operation: { try await makeClient(transport).station(id: "999000001") }) {
            if case .providerFailure = $0 { true } else { false }
        }
    }

    private func makeClient(_ transport: FakeHTTPTransport) -> GoingElectricClient {
        GoingElectricClient(transport: transport, secrets: FakeSecretProvider(key: key), clock: MutableFakeClock(now: .distantPast))
    }

    private func expectError<T: Sendable>(_ expected: ChargingStationError, key: String, operation: () async throws -> T) async {
        await expectCase(key: key, operation: operation) { $0 == expected }
    }

    private func expectCase<T: Sendable>(key: String, operation: () async throws -> T, matches: (ChargingStationError) -> Bool) async {
        do {
            _ = try await operation()
            Issue.record("Expected ChargingStationError")
        } catch let error as ChargingStationError {
            #expect(matches(error))
            #expect(!associatedMessage(error).contains(key))
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
    }

    private func associatedMessage(_ error: ChargingStationError) -> String {
        switch error {
        case let .transportFailure(message), let .providerFailure(message), let .malformedResponse(message), let .credentialRejected(message), let .invalidRequest(message): message
        case .missingAPIKey, .rateLimited, .credentialRevoked: ""
        }
    }
}
