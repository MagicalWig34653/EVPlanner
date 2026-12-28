import EVApplication
import EVCore
import EVDomain
import Foundation
import Testing

@Suite("Find nearby charging stations")
struct FindNearbyChargingStationsUseCaseTests {
    private let coordinate = Coordinate(latitude: 52.52, longitude: 13.4)
    private let radius = Distance.kilometers(15)
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func cacheHitWinsAndDisclosesCachedFetchTime() async throws {
        let fetchedAt = now.addingTimeInterval(-7_200)
        let cached = CachedChargingStation(station: station(), fetchedAt: fetchedAt, expiresAt: now.addingTimeInterval(60))
        let cache = FakeChargingStationCache(fetched: [cached])
        let port = FakeChargingStationPort(result: .success([station(upstreamID: "live")]))
        let useCase = makeUseCase(port: port, cache: cache)

        let result = try await useCase.stations(nearby: coordinate, radius: radius, connectors: [])

        #expect(await port.calls.isEmpty)
        #expect(result.count == 1)
        #expect(result.first?.disclosure == .discloseFetchTime(fetchedAt))
    }

    @Test func cacheMissFetchesLiveStoresWithPolicyTTLAndReturnsRecent() async throws {
        let liveStation = station()
        let cache = FakeChargingStationCache()
        let port = FakeChargingStationPort(result: .success([liveStation]))
        let useCase = makeUseCase(port: port, cache: cache)

        let result = try await useCase.stations(nearby: coordinate, radius: radius, connectors: [])

        #expect(await port.calls == [.init(coordinate: coordinate, radius: radius, connectors: [])])
        let storeCall = try #require(await cache.storeCalls.first)
        let entry = try #require(storeCall.first)
        #expect(storeCall.count == 1)
        #expect(entry.station == liveStation)
        #expect(entry.fetchedAt == now)
        #expect(entry.expiresAt == now.addingTimeInterval(86_400))
        #expect(result.first?.disclosure == .recent)
    }

    /// `ChargingStationCachePort`'s cache key is coordinate+radius only (Slice
    /// 4) - it cannot record which `connectors` filter produced a cached row.
    /// A connector-filtered request must therefore never read a cache entry
    /// populated by a different (or no) filter, and must never populate the
    /// cache itself, even though a matching cache entry exists for this
    /// coordinate+radius (Codex review, Slice 6).
    @Test func connectorFilteredRequestBypassesCacheEntirely() async throws {
        let cached = CachedChargingStation(station: station(), fetchedAt: now.addingTimeInterval(-120), expiresAt: now.addingTimeInterval(60))
        let cache = FakeChargingStationCache(fetched: [cached])
        let port = FakeChargingStationPort(result: .success([station(upstreamID: "live")]))
        let useCase = makeUseCase(port: port, cache: cache)

        let result = try await useCase.stations(nearby: coordinate, radius: radius, connectors: [.ccs])

        #expect(await cache.fetchCalls.isEmpty)
        #expect(await port.calls == [.init(coordinate: coordinate, radius: radius, connectors: [.ccs])])
        #expect(await cache.storeCalls.isEmpty)
        #expect(result.count == 1)
    }

    /// `GoingElectricClient` silently omits its `plugs` filter (returning
    /// every station, unfiltered) when none of the requested connector types
    /// map to a supported provider code - so the use case must apply its own
    /// client-side filter rather than trusting the provider's result set to
    /// already match the request (Codex review, Slice 6).
    @Test func clientSideFilterExcludesStationsWithoutARequestedConnector() async throws {
        let compatible = station(upstreamID: "compatible")
        let incompatible = station(upstreamID: "incompatible", connectorType: .chademo)
        let port = FakeChargingStationPort(result: .success([compatible, incompatible]))
        let useCase = makeUseCase(port: port, cache: FakeChargingStationCache())

        let result = try await useCase.stations(nearby: coordinate, radius: radius, connectors: [.ccs])

        #expect(result.map(\.station.id) == [compatible.id])
    }

    @Test func emptyLiveResultIsNotStored() async throws {
        let cache = FakeChargingStationCache()
        let port = FakeChargingStationPort(result: .success([]))

        let result = try await makeUseCase(port: port, cache: cache)
            .stations(nearby: coordinate, radius: radius, connectors: [.ccs])

        #expect(result.isEmpty)
        #expect(await port.calls.count == 1)
        #expect(await cache.storeCalls.isEmpty)
    }

    @Test func chargingStationErrorPropagatesUnwrapped() async {
        let expected = ChargingStationError.transportFailure("offline")
        let useCase = makeUseCase(
            port: FakeChargingStationPort(result: .failure(expected)),
            cache: FakeChargingStationCache()
        )

        await #expect(throws: expected) {
            try await useCase.stations(nearby: coordinate, radius: radius, connectors: [.ccs])
        }
    }

    @Test func disclosedStationRejectsMissingObservations() {
        #expect(throws: DisclosedChargingStation.ConstructionError.noObservations) {
            try DisclosedChargingStation(station: station(observations: []), fetchedAt: now, asOf: now)
        }
    }

    private func makeUseCase(port: FakeChargingStationPort, cache: FakeChargingStationCache) -> FindNearbyChargingStationsUseCase {
        FindNearbyChargingStationsUseCase(stationPort: port, cache: cache, clock: FakeChargingClock(now: now))
    }

    private func station(
        upstreamID: String = "ge-1",
        connectorType: ConnectorType = .ccs,
        observations: [ChargingDataObservation]? = nil
    ) -> ChargingStation {
        let source = ChargingDataObservation.SourceID(raw: "goingelectric")
        return ChargingStation(
            id: ChargingSiteID(),
            coordinate: coordinate,
            operatorIdentity: OrganizationIdentity(id: "operator", displayName: "Operator", role: .chargePointOperator),
            connectors: [ConnectorCapability(connectorType: connectorType, maxPower: .kilowatts(150))],
            accessRestriction: .publicAccess,
            observations: observations ?? [ChargingDataObservation(source: source, upstreamStationID: upstreamID, fetchedAt: now, freshness: .fresh, detailURL: nil)],
            identity: ChargingSiteIdentity(confidence: .singleSource, mergedFrom: [source])
        )
    }
}
