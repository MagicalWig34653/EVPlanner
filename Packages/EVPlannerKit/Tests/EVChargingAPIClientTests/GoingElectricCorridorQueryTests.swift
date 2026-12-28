import EVApplication
import EVCore
import EVDomain
import Foundation
import Testing
@testable import EVChargingAPIClient

@Suite("GoingElectric corridor query")
struct GoingElectricCorridorQueryTests {
    private let endpoint = URL(string: "https://api.goingelectric.de/chargepoints/")!
    private let key = "test-key-not-real"

    @Test func emptyCorridorMakesNoRequest() async throws {
        let transport = FakeHTTPTransport(responses: [])
        let result = try await client(transport).stations(
            inCorridor: RouteCorridor(tiles: []),
            connectors: []
        )

        #expect(result.isEmpty)
        #expect(await transport.capturedRequests.isEmpty)
    }

    @Test func singleTileBuildsBoundingBoxRequest() async throws {
        let tile = box(48, 11, 49, 12)
        let transport = transport(responses: [page(ids: ["one"])])

        _ = try await client(transport).stations(
            inCorridor: RouteCorridor(tiles: [tile]),
            connectors: [.ccs, .type2, .chademo]
        )

        let request = try #require(await transport.capturedRequests.first)
        let query = query(of: request)
        #expect(query["key"] == key)
        #expect(query["sw_lat"] == "48.0")
        #expect(query["sw_lng"] == "11.0")
        #expect(query["ne_lat"] == "49.0")
        #expect(query["ne_lng"] == "12.0")
        #expect(query["plugs"] == "CCS,Typ2,CHAdeMO")
        #expect(query["startkey"] == nil)
    }

    @Test func multipleTilesAreRequestedInOrder() async throws {
        let first = box(48, 11, 49, 12)
        let second = box(50, 13, 51, 14)
        let transport = transport(responses: [page(ids: ["one"]), page(ids: ["two"])])

        _ = try await client(transport).stations(
            inCorridor: RouteCorridor(tiles: [first, second]),
            connectors: []
        )

        let requests = await transport.capturedRequests
        #expect(requests.count == 2)
        #expect(requests.map { query(of: $0)["sw_lat"] } == ["48.0", "50.0"])
    }

    @Test func fullPageContinuesWithRunningOffsetAndShortPageStops() async throws {
        let transport = transport(responses: [
            page(ids: (0..<500).map { "first-\($0)" }),
            page(ids: ["last"]),
        ])

        let result = try await client(transport).stations(
            inCorridor: RouteCorridor(tiles: [box(48, 11, 49, 12)]),
            connectors: []
        )

        let requests = await transport.capturedRequests
        #expect(requests.count == 2)
        #expect(query(of: requests[0])["startkey"] == nil)
        #expect(query(of: requests[1])["startkey"] == "500")
        #expect(result.count == 501)
    }

    @Test func paginationStopsAtTenPages() async throws {
        let fullPage = page(ids: (0..<500).map { "station-\($0)" })
        let transport = transport(responses: Array(repeating: fullPage, count: 10))

        _ = try await client(transport).stations(
            inCorridor: RouteCorridor(tiles: [box(48, 11, 49, 12)]),
            connectors: []
        )

        let requests = await transport.capturedRequests
        #expect(requests.count == 10)
        #expect(query(of: requests[9])["startkey"] == "4500")
    }

    @Test func overlappingTilesDeduplicateSameUpstreamObservation() async throws {
        let transport = transport(responses: [page(ids: ["shared"]), page(ids: ["shared"])])

        let result = try await client(transport).stations(
            inCorridor: RouteCorridor(tiles: [box(48, 11, 49, 12), box(48.5, 11.5, 49.5, 12.5)]),
            connectors: []
        )

        #expect(result.count == 1)
        #expect(result.first?.observations.first?.upstreamStationID == "shared")
    }

    private func client(_ transport: FakeHTTPTransport) -> GoingElectricClient {
        GoingElectricClient(
            transport: transport,
            secrets: FakeSecretProvider(key: key),
            clock: MutableFakeClock(now: .distantPast)
        )
    }

    private func transport(responses: [Data]) -> FakeHTTPTransport {
        FakeHTTPTransport(responses: responses.map {
            .success(($0, httpResponse(url: endpoint, statusCode: 200)))
        })
    }

    private func box(_ swLat: Double, _ swLng: Double, _ neLat: Double, _ neLng: Double) -> BoundingBox {
        BoundingBox(
            southWest: Coordinate(latitude: swLat, longitude: swLng),
            northEast: Coordinate(latitude: neLat, longitude: neLng)
        )
    }

    private func query(of request: URLRequest) -> [String: String] {
        let items = request.url.flatMap {
            URLComponents(url: $0, resolvingAgainstBaseURL: false)?.queryItems
        } ?? []
        return Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value ?? "") })
    }

    private func page(ids: [String]) -> Data {
        let entries = ids.map {
            #"{"ge_id":"\#($0)","name":"Station","coordinates":{"lat":48.1,"lng":11.5},"operator":"Operator","chargepoints":[{"type":"Typ2","power":22}]}"#
        }
        return Data("{\"chargelocations\":[\(entries.joined(separator: ","))]}".utf8)
    }
}
