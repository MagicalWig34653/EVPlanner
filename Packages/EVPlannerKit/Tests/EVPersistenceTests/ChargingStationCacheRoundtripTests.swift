import EVApplication
import EVCore
import EVDomain
import Foundation
import SwiftData
import Testing
@testable import EVPersistence

// See CloudKitSchemaLintTests.swift's `.serialized` comment for why every
// suite in this target uses it.
@Suite("Charging-station cache persistence", .serialized)
struct ChargingStationCacheRoundtripTests {
    @Test func storeThenFetchByUpstreamIDReturnsEqualEntry() async throws {
        let store = try makeStore()
        let entry = PersistenceFixtures.cachedChargingStation()
        try await store.store([entry])
        #expect(try await store.fetch(upstreamIDs: ["ge-1"], asOf: entry.fetchedAt) == [entry])
    }

    @Test func ttlBoundaryExcludesEntryExactlyAtExpiry() async throws {
        let store = try makeStore()
        let entry = PersistenceFixtures.cachedChargingStation()
        try await store.store([entry])
        #expect(try await store.fetch(upstreamIDs: ["ge-1"], asOf: entry.expiresAt.addingTimeInterval(-1)) == [entry])
        #expect(try await store.fetch(upstreamIDs: ["ge-1"], asOf: entry.expiresAt).isEmpty)
    }

    @Test func nearbyFetchReturnsOnlyStationInsideRadius() async throws {
        let store = try makeStore()
        let near = PersistenceFixtures.cachedChargingStation(upstreamStationID: "near")
        let far = PersistenceFixtures.cachedChargingStation(
            upstreamStationID: "far",
            coordinate: Coordinate(latitude: 49.0, longitude: 12.0)
        )
        try await store.store([near, far])
        let result = try await store.fetch(near: near.station.coordinate, radius: .kilometers(2), asOf: near.fetchedAt)
        #expect(result == [near])
    }

    @Test func restoringSameUpstreamIDUpdatesWithoutDuplicate() async throws {
        let container = try PersistenceContainerFactory.makeContainer(inMemory: true)
        let store = PersistenceStore(modelContainer: container)
        let first = PersistenceFixtures.cachedChargingStation()
        let second = PersistenceFixtures.cachedChargingStation(
            fetchedAt: first.fetchedAt.addingTimeInterval(60),
            expiresAt: first.expiresAt.addingTimeInterval(60)
        )
        try await store.store([first])
        try await store.store([second])

        let context = ModelContext(container)
        let records = try context.fetch(FetchDescriptor<ChargingStationCacheRecord>())
        #expect(records.count == 1)
        #expect(records.first?.fetchedAt == second.fetchedAt)
    }

    @Test func deleteExpiredRemovesOnlyExpiredRows() async throws {
        let store = try makeStore()
        let now = Date(timeIntervalSince1970: 1_700_000_100)
        let expired = PersistenceFixtures.cachedChargingStation(upstreamStationID: "expired", expiresAt: now)
        let valid = PersistenceFixtures.cachedChargingStation(upstreamStationID: "valid", expiresAt: now.addingTimeInterval(1))
        try await store.store([expired, valid])
        try await store.deleteExpired(asOf: now)
        let result = try await store.fetch(upstreamIDs: ["expired", "valid"], asOf: now)
        #expect(result == [valid])
    }

    @Test func deleteAllRemovesEveryRow() async throws {
        let store = try makeStore()
        let entries = [
            PersistenceFixtures.cachedChargingStation(upstreamStationID: "one"),
            PersistenceFixtures.cachedChargingStation(upstreamStationID: "two"),
        ]
        try await store.store(entries)
        try await store.deleteAll()
        #expect(try await store.fetch(upstreamIDs: ["one", "two"], asOf: entries[0].fetchedAt).isEmpty)
    }

    @Test func fetchThrowsWhenPayloadIdentityDisagreesWithColumns() async throws {
        let container = try PersistenceContainerFactory.makeContainer(inMemory: true)
        let context = ModelContext(container)
        let payloadEntry = PersistenceFixtures.cachedChargingStation(upstreamStationID: "payload-id")
        let corruptedRecord = try ChargingStationCacheRecord.makeRecord(from: payloadEntry)
        corruptedRecord.upstreamStationID = "column-id"
        context.insert(corruptedRecord)
        try context.save()

        let store = PersistenceStore(modelContainer: container)
        do {
            _ = try await store.fetch(upstreamIDs: ["column-id"], asOf: payloadEntry.fetchedAt)
            Issue.record("Expected cache fetch to throw on identity mismatch")
        } catch is PersistenceError {
            // expected
        }
    }

    private func makeStore() throws -> PersistenceStore {
        PersistenceStore(modelContainer: try PersistenceContainerFactory.makeContainer(inMemory: true))
    }
}
