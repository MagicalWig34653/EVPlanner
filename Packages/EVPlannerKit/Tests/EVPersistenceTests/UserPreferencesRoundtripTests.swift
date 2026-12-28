import EVCore
import EVDomain
import Foundation
import SwiftData
import Testing
@testable import EVPersistence

@Suite("UserPreferences persistence roundtrip", .serialized)
struct UserPreferencesRoundtripTests {
    @Test func fetchBeforeAnySaveReturnsDefaults() async throws {
        let store = PersistenceStore(modelContainer: try PersistenceContainerFactory.makeContainer(inMemory: true))
        #expect(try await store.fetchPreferences() == UserPreferences())
    }

    @Test func saveThenFetchReturnsEqualValue() async throws {
        let store = PersistenceStore(modelContainer: try PersistenceContainerFactory.makeContainer(inMemory: true))
        let preferences = preferences(avoidsTolls: true)

        try await store.save(preferences)

        #expect(try await store.fetchPreferences() == preferences)
    }

    @Test func saveTwiceUpdatesInPlaceRatherThanInsertingASecondRow() async throws {
        let container = try PersistenceContainerFactory.makeContainer(inMemory: true)
        let store = PersistenceStore(modelContainer: container)

        try await store.save(preferences(avoidsTolls: false))
        try await store.save(preferences(avoidsTolls: true))

        #expect(try await store.fetchPreferences() == preferences(avoidsTolls: true))

        let context = ModelContext(container)
        let rows = try context.fetch(FetchDescriptor<UserPreferencesRecord>())
        #expect(rows.count == 1)
    }

    // `UserPreferencesRecord.id` has no uniqueness constraint (CloudKit
    // forbids one, per the record's own doc comment), so a multi-device
    // CloudKit merge could in principle leave two rows both claiming
    // `singletonID`. Simulating that directly against a raw `ModelContext`
    // (bypassing `PersistenceStore.save()`'s own dedup) is the only way to
    // exercise that scenario without an actual CloudKit account - it mimics
    // what a merge would hand SwiftData: two independently-inserted rows
    // with the same `id`.
    @Test func fetchReconcilesDuplicateRowsByKeepingTheMostRecentlyUpdatedOne() async throws {
        let container = try PersistenceContainerFactory.makeContainer(inMemory: true)
        let context = ModelContext(container)
        let older = try UserPreferencesRecord(
            id: UserPreferencesRecord.singletonID,
            schemaVersion: UserPreferencesRecord.currentSchemaVersion,
            payload: JSONEncoder().encode(preferences(avoidsTolls: false)),
            updatedAt: Date(timeIntervalSince1970: 1_000)
        )
        let newer = try UserPreferencesRecord(
            id: UserPreferencesRecord.singletonID,
            schemaVersion: UserPreferencesRecord.currentSchemaVersion,
            payload: JSONEncoder().encode(preferences(avoidsTolls: true)),
            updatedAt: Date(timeIntervalSince1970: 2_000)
        )
        context.insert(older)
        context.insert(newer)
        try context.save()

        let store = PersistenceStore(modelContainer: container)
        #expect(try await store.fetchPreferences() == preferences(avoidsTolls: true))

        let remaining = try context.fetch(FetchDescriptor<UserPreferencesRecord>())
        #expect(remaining.count == 1)
        #expect(remaining.first?.updatedAt == Date(timeIntervalSince1970: 2_000))
    }

    @Test func saveReconcilesDuplicateRowsBeforeUpdatingTheCanonicalOne() async throws {
        let container = try PersistenceContainerFactory.makeContainer(inMemory: true)
        let context = ModelContext(container)
        let older = try UserPreferencesRecord(
            id: UserPreferencesRecord.singletonID,
            schemaVersion: UserPreferencesRecord.currentSchemaVersion,
            payload: JSONEncoder().encode(preferences(avoidsTolls: false)),
            updatedAt: Date(timeIntervalSince1970: 1_000)
        )
        let newer = try UserPreferencesRecord(
            id: UserPreferencesRecord.singletonID,
            schemaVersion: UserPreferencesRecord.currentSchemaVersion,
            payload: JSONEncoder().encode(preferences(avoidsTolls: true)),
            updatedAt: Date(timeIntervalSince1970: 2_000)
        )
        context.insert(older)
        context.insert(newer)
        try context.save()

        let store = PersistenceStore(modelContainer: container)
        try await store.save(preferences(avoidsTolls: false))

        #expect(try await store.fetchPreferences() == preferences(avoidsTolls: false))
        let remaining = try context.fetch(FetchDescriptor<UserPreferencesRecord>())
        #expect(remaining.count == 1)
    }

    // The original reconciliation picked the tied-`updatedAt` winner via
    // `max(by:)`'s array-position tiebreak, which silently depends on
    // `fetch()`'s unspecified ordering - the exact dependency reconciliation
    // exists to remove (stop-time review finding). This proves the fix:
    // the same two duplicate rows, inserted in opposite orders into two
    // otherwise-identical stores, must resolve to the identical winner.
    @Test func reconciliationOnATimestampTieIsDeterministicRegardlessOfInsertionOrder() async throws {
        let payloadA = try JSONEncoder().encode(preferences(avoidsTolls: false))
        let payloadB = try JSONEncoder().encode(preferences(avoidsTolls: true))
        let tiedTimestamp = Date(timeIntervalSince1970: 5_000)
        let bWins = payloadB.base64EncodedString() > payloadA.base64EncodedString()

        func makeRecord(payload: Data) -> UserPreferencesRecord {
            UserPreferencesRecord(
                id: UserPreferencesRecord.singletonID,
                schemaVersion: UserPreferencesRecord.currentSchemaVersion,
                payload: payload,
                updatedAt: tiedTimestamp
            )
        }

        let containerInsertedAThenB = try PersistenceContainerFactory.makeContainer(inMemory: true)
        let contextAThenB = ModelContext(containerInsertedAThenB)
        contextAThenB.insert(makeRecord(payload: payloadA))
        contextAThenB.insert(makeRecord(payload: payloadB))
        try contextAThenB.save()
        let resultAThenB = try await PersistenceStore(modelContainer: containerInsertedAThenB).fetchPreferences()

        let containerInsertedBThenA = try PersistenceContainerFactory.makeContainer(inMemory: true)
        let contextBThenA = ModelContext(containerInsertedBThenA)
        contextBThenA.insert(makeRecord(payload: payloadB))
        contextBThenA.insert(makeRecord(payload: payloadA))
        try contextBThenA.save()
        let resultBThenA = try await PersistenceStore(modelContainer: containerInsertedBThenA).fetchPreferences()

        #expect(resultAThenB == resultBThenA)
        #expect(resultAThenB == (bWins ? preferences(avoidsTolls: true) : preferences(avoidsTolls: false)))
    }

    // A first fix for the tie-break above compared only `payload`, so an
    // equal-`updatedAt`, equal-`payload`, *different-`schemaVersion`* pair
    // still fell through to `max(by:)`'s array-position behavior - and
    // worse, could have picked the unsupported-schema-version row as
    // canonical, deleting the one decodable duplicate before `toDomain()`
    // ever got a chance to throw on the survivor (stop-time review
    // finding). This is the literal scenario from that finding: identical
    // payloads, differing schema versions, reversed insertion order.
    //
    // Reconciliation reads the current-schema row regardless of insertion
    // order, but - per a *second* stop-time finding - must never delete the
    // schema-mismatched row either: it could be legitimate newer data from
    // a newer app version (a rollback, or a device that already upgraded),
    // and deleting it the moment this older build merely reads preferences
    // would be permanent, silent data loss. Both rows must therefore still
    // exist afterward.
    @Test func reconciliationPrefersTheCurrentSchemaVersionAndNeverDeletesTheUnsupportedRow() async throws {
        let payload = try JSONEncoder().encode(preferences(avoidsTolls: true))
        let tiedTimestamp = Date(timeIntervalSince1970: 9_000)
        let unsupportedSchemaVersion = UserPreferencesRecord.currentSchemaVersion + 1

        func makeRecord(schemaVersion: Int) -> UserPreferencesRecord {
            UserPreferencesRecord(
                id: UserPreferencesRecord.singletonID,
                schemaVersion: schemaVersion,
                payload: payload,
                updatedAt: tiedTimestamp
            )
        }

        let containerCurrentThenUnsupported = try PersistenceContainerFactory.makeContainer(inMemory: true)
        let contextCurrentThenUnsupported = ModelContext(containerCurrentThenUnsupported)
        contextCurrentThenUnsupported.insert(makeRecord(schemaVersion: UserPreferencesRecord.currentSchemaVersion))
        contextCurrentThenUnsupported.insert(makeRecord(schemaVersion: unsupportedSchemaVersion))
        try contextCurrentThenUnsupported.save()
        let resultCurrentThenUnsupported = try await PersistenceStore(modelContainer: containerCurrentThenUnsupported).fetchPreferences()

        let containerUnsupportedThenCurrent = try PersistenceContainerFactory.makeContainer(inMemory: true)
        let contextUnsupportedThenCurrent = ModelContext(containerUnsupportedThenCurrent)
        contextUnsupportedThenCurrent.insert(makeRecord(schemaVersion: unsupportedSchemaVersion))
        contextUnsupportedThenCurrent.insert(makeRecord(schemaVersion: UserPreferencesRecord.currentSchemaVersion))
        try contextUnsupportedThenCurrent.save()
        let resultUnsupportedThenCurrent = try await PersistenceStore(modelContainer: containerUnsupportedThenCurrent).fetchPreferences()

        // Neither fetch throws `unknownSchemaVersion`: the decodable
        // duplicate is found regardless of which row `fetch()` happened to
        // return first.
        #expect(resultCurrentThenUnsupported == preferences(avoidsTolls: true))
        #expect(resultUnsupportedThenCurrent == preferences(avoidsTolls: true))

        // Both rows still exist: the schema-mismatched one was read, used
        // to decide it isn't decodable, and then left alone - not deleted.
        let remaining = try contextCurrentThenUnsupported.fetch(FetchDescriptor<UserPreferencesRecord>())
        #expect(remaining.count == 2)
        #expect(remaining.contains { $0.schemaVersion == unsupportedSchemaVersion })
    }

    // The rollback/mixed-fleet case the second stop-time finding named
    // directly: only an *unsupported-schema* row exists (no current-schema
    // row at all yet, e.g. a device fully upgraded to a newer app version
    // before this older build ever ran again). `fetchPreferences()` must
    // fail loudly - never fabricate `UserPreferences()` defaults, which
    // would hide that real data exists - and `save()` must still work,
    // by inserting this build's own row alongside the untouched foreign
    // one, not by overwriting or deleting it.
    @Test func onlyAnUnsupportedSchemaRowExistsFetchThrowsButSaveStillSucceedsWithoutDeletingIt() async throws {
        let container = try PersistenceContainerFactory.makeContainer(inMemory: true)
        let context = ModelContext(container)
        let unsupportedSchemaVersion = UserPreferencesRecord.currentSchemaVersion + 1
        let foreign = UserPreferencesRecord(
            id: UserPreferencesRecord.singletonID,
            schemaVersion: unsupportedSchemaVersion,
            payload: try JSONEncoder().encode(preferences(avoidsTolls: true)),
            updatedAt: Date(timeIntervalSince1970: 3_000)
        )
        context.insert(foreign)
        try context.save()

        let store = PersistenceStore(modelContainer: container)
        await #expect(throws: PersistenceError.unknownSchemaVersion(unsupportedSchemaVersion)) {
            try await store.fetchPreferences()
        }

        try await store.save(preferences(avoidsTolls: false))

        #expect(try await store.fetchPreferences() == preferences(avoidsTolls: false))
        let remaining = try context.fetch(FetchDescriptor<UserPreferencesRecord>())
        #expect(remaining.count == 2)
        #expect(remaining.contains { $0.schemaVersion == unsupportedSchemaVersion })
        #expect(remaining.contains { $0.schemaVersion == UserPreferencesRecord.currentSchemaVersion })
    }

    private func preferences(avoidsTolls: Bool) -> UserPreferences {
        UserPreferences(
            navigation: NavigationPreferences(
                defaultOptimizationProfileID: "balanced",
                minimumStateOfCharge: StateOfCharge(percentage: 15),
                minimumStationPower: .kilowatts(50),
                avoidsTolls: avoidsTolls,
                avoidsHighways: false
            ),
            map: MapPreferences(displayMode: .hybrid, showsTraffic: true)
        )
    }
}
