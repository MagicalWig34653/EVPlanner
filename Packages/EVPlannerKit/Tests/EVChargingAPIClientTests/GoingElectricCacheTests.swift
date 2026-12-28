import EVApplication
import EVCore
import EVDomain
import Foundation
import Testing
@testable import EVChargingAPIClient

@Suite("GoingElectric cache policy")
struct GoingElectricCacheTests {
    @Test func storeUsesExactlyTwentyFourHoursFromFetchedAt() async throws {
        let storage = InMemoryChargingStationCache()
        let cache = GoingElectricCache(storage: storage, clock: MutableFakeClock(now: .distantPast))
        let fetchedAt = Date(timeIntervalSince1970: 1_700_000_000)
        try await cache.store([station()], fetchedAt: fetchedAt)
        let entry = try #require(await storage.entries.first)
        #expect(entry.expiresAt == fetchedAt.addingTimeInterval(24 * 60 * 60))
    }

    @Test func fetchMethodsUseCurrentClockAndStorageExpiryFiltering() async throws {
        let fetchedAt = Date(timeIntervalSince1970: 1_700_000_000)
        let clock = MutableFakeClock(now: fetchedAt)
        let storage = InMemoryChargingStationCache()
        let cache = GoingElectricCache(storage: storage, clock: clock)
        try await cache.store([station()], fetchedAt: fetchedAt)

        #expect(try await cache.fetch(upstreamIDs: ["ge-1"]).count == 1)
        #expect(try await cache.fetch(near: station().coordinate, radius: .kilometers(1)).count == 1)
        clock.now = fetchedAt.addingTimeInterval(24 * 60 * 60)
        #expect(try await cache.fetch(upstreamIDs: ["ge-1"]).isEmpty)
        #expect(try await cache.fetch(near: station().coordinate, radius: .kilometers(1)).isEmpty)
    }

    @Test func deletionCallsThroughUsingCurrentClock() async throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let storage = InMemoryChargingStationCache()
        let cache = GoingElectricCache(storage: storage, clock: MutableFakeClock(now: now))
        try await cache.deleteExpired()
        try await cache.deleteAll()
        #expect(await storage.deleteExpiredDates == [now])
        #expect(await storage.deleteAllCallCount == 1)
    }

    private func station() -> ChargingStation {
        let source = ChargingDataObservation.SourceID(raw: "goingelectric")
        return ChargingStation(
            id: ChargingSiteID(),
            coordinate: Coordinate(latitude: 48.1351, longitude: 11.5820),
            operatorIdentity: OrganizationIdentity(id: "operator", displayName: "Operator", role: .chargePointOperator),
            connectors: [ConnectorCapability(connectorType: .type2, maxPower: .kilowatts(22))],
            accessRestriction: .unknown,
            observations: [.init(source: source, upstreamStationID: "ge-1", fetchedAt: .distantPast, freshness: .fresh, detailURL: nil)],
            identity: ChargingSiteIdentity(confidence: .singleSource, mergedFrom: [source])
        )
    }
}

actor InMemoryChargingStationCache: ChargingStationCachePort {
    private(set) var entries: [CachedChargingStation] = []
    private(set) var deleteExpiredDates: [Date] = []
    private(set) var deleteAllCallCount = 0

    func store(_ entries: [CachedChargingStation]) async throws { self.entries.append(contentsOf: entries) }

    func fetch(upstreamIDs: [String], asOf now: Date) async throws -> [CachedChargingStation] {
        entries.filter { entry in
            now < entry.expiresAt && entry.station.observations.first.map { upstreamIDs.contains($0.upstreamStationID) } == true
        }
    }

    func fetch(near coordinate: Coordinate, radius: Distance, asOf now: Date) async throws -> [CachedChargingStation] {
        entries.filter { now < $0.expiresAt && $0.station.coordinate.greatCircleDistance(to: coordinate) <= radius }
    }

    func deleteExpired(asOf now: Date) async throws {
        deleteExpiredDates.append(now)
        entries.removeAll { $0.expiresAt <= now }
    }

    func deleteAll() async throws {
        deleteAllCallCount += 1
        entries.removeAll()
    }
}
