import EVCore
import EVDomain
import Foundation
import Testing
@testable import EVPersistence

// See CloudKitSchemaLintTests.swift's `.serialized` comment for why every
// suite in this target uses it.
@Suite("VehicleProfile persistence roundtrip", .serialized)
struct VehicleProfileRoundtripTests {
    @Test func saveThenFetchReturnsEqualValue() async throws {
        let store = PersistenceStore(modelContainer: try PersistenceContainerFactory.makeContainer(inMemory: true))
        let profile = PersistenceFixtures.vehicleProfile()

        try await store.save(profile)
        let fetched = try await store.fetch(id: profile.id)

        #expect(fetched == profile)
    }

    @Test func fetchMissingReturnsNil() async throws {
        let store = PersistenceStore(modelContainer: try PersistenceContainerFactory.makeContainer(inMemory: true))
        #expect(try await store.fetch(id: VehicleProfileID()) == nil)
    }

    @Test func saveTwiceUpdatesInPlaceRatherThanDuplicating() async throws {
        let store = PersistenceStore(modelContainer: try PersistenceContainerFactory.makeContainer(inMemory: true))
        let original = PersistenceFixtures.vehicleProfile(name: "Original")
        try await store.save(original)

        var renamed = original
        renamed.name = "Renamed"
        try await store.save(renamed)

        let all: [VehicleProfile] = try await store.fetchAll()
        #expect(all.count == 1)
        #expect(all.first?.name == "Renamed")
    }

    @Test func deleteRemovesTheRecord() async throws {
        let store = PersistenceStore(modelContainer: try PersistenceContainerFactory.makeContainer(inMemory: true))
        let profile = PersistenceFixtures.vehicleProfile()
        try await store.save(profile)

        try await store.delete(id: profile.id)

        #expect(try await store.fetch(id: profile.id) == nil)
    }
}
