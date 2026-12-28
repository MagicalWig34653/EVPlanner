import EVApplication
import EVCore
import EVDomain
import Foundation

actor FakeChargingStationPort: ChargingStationPort {
    struct Call: Sendable, Equatable {
        let coordinate: Coordinate
        let radius: Distance
        let connectors: [ConnectorType]
    }

    private let result: Result<[ChargingStation], Error>
    private(set) var calls: [Call] = []

    init(result: Result<[ChargingStation], Error>) { self.result = result }

    func stations(nearby coordinate: Coordinate, radius: Distance, connectors: [ConnectorType]) async throws -> [ChargingStation] {
        calls.append(Call(coordinate: coordinate, radius: radius, connectors: connectors))
        return try result.get()
    }

    /// Not exercised by this fake's existing consumers (`FindNearbyChargingStationsUseCase`,
    /// `ChargingStationsModel`) — Slice 7's corridor tests use their own
    /// self-contained fake instead. Stubbed only so this type keeps conforming
    /// to the widened `ChargingStationPort`.
    func stations(inCorridor corridor: RouteCorridor, connectors: [ConnectorType]) async throws -> [ChargingStation] {
        []
    }

    func station(id upstreamID: String) async throws -> ChargingStation? { nil }
}

actor FakeChargingStationCache: ChargingStationCachePort {
    struct FetchCall: Sendable, Equatable {
        let coordinate: Coordinate
        let radius: Distance
        let asOf: Date
    }

    private let fetched: [CachedChargingStation]
    private(set) var fetchCalls: [FetchCall] = []
    private(set) var storeCalls: [[CachedChargingStation]] = []

    init(fetched: [CachedChargingStation] = []) { self.fetched = fetched }

    func store(_ entries: [CachedChargingStation]) async throws { storeCalls.append(entries) }
    func fetch(upstreamIDs: [String], asOf now: Date) async throws -> [CachedChargingStation] { [] }
    func fetch(near coordinate: Coordinate, radius: Distance, asOf now: Date) async throws -> [CachedChargingStation] {
        fetchCalls.append(FetchCall(coordinate: coordinate, radius: radius, asOf: now))
        return fetched
    }
    func deleteExpired(asOf now: Date) async throws {}
    func deleteAll() async throws {}
}

struct FakeChargingClock: ClockProviding {
    let now: Date
}
