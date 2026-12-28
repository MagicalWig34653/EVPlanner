import EVCore
import EVDomain
import Foundation
import SwiftData
import Testing
@testable import EVPersistence

// See CloudKitSchemaLintTests.swift's `.serialized` comment for why every
// suite in this target uses it.
@Suite("ActiveTrip persistence roundtrip", .serialized)
struct ActiveTripRoundtripTests {
    @Test func saveThenFetchReturnsEqualValue() async throws {
        let store = PersistenceStore(modelContainer: try PersistenceContainerFactory.makeContainer(inMemory: true))
        let planID = TripPlanID()
        let revisionID = TripPlanRevisionID()
        let trip = try PersistenceFixtures.activeTrip(
            tripPlanID: planID,
            revisionID: revisionID,
            state: .driving(legIndex: 1),
            totalLegCount: 3
        )

        try await store.save(trip)
        let fetched = try await store.fetch(id: trip.id)

        #expect(fetched == trip)
    }

    @Test func fetchActiveTripForPlanFindsItByForeignKey() async throws {
        let store = PersistenceStore(modelContainer: try PersistenceContainerFactory.makeContainer(inMemory: true))
        let planID = TripPlanID()
        let trip = try PersistenceFixtures.activeTrip(tripPlanID: planID, revisionID: TripPlanRevisionID())
        try await store.save(trip)

        let fetched = try await store.fetchActiveTrip(forPlan: planID)

        #expect(fetched == trip)
    }

    @Test func savingATransitionedCopyUpdatesInPlace() async throws {
        let store = PersistenceStore(modelContainer: try PersistenceContainerFactory.makeContainer(inMemory: true))
        let trip = try PersistenceFixtures.activeTrip(
            tripPlanID: TripPlanID(),
            revisionID: TripPlanRevisionID(),
            state: .preparing,
            totalLegCount: 2
        )
        try await store.save(trip)

        let driving = try trip.transitioning(to: .driving(legIndex: 0))
        try await store.save(driving)

        let fetched = try await store.fetch(id: trip.id)
        #expect(fetched?.state == .driving(legIndex: 0))
    }

    @Test func deleteRemovesTheRecord() async throws {
        let store = PersistenceStore(modelContainer: try PersistenceContainerFactory.makeContainer(inMemory: true))
        let trip = try PersistenceFixtures.activeTrip(tripPlanID: TripPlanID(), revisionID: TripPlanRevisionID())
        try await store.save(trip)

        try await store.delete(id: trip.id)

        #expect(try await store.fetch(id: trip.id) == nil)
    }

    // Regression test for a Codex finding: toDomain() decoded and returned
    // `payload` unconditionally, even when it disagreed with the `id`/
    // `tripPlanID` columns used to select the record — a malformed record
    // could be returned under the wrong identity instead of failing loudly.
    // Constructs the mismatch directly against the record type (bypassing
    // the mapper's own `makeRecord(from:)`, which cannot produce this state)
    // to reproduce the exact literal scenario, not just assert the fix
    // "in the abstract."
    @Test func fetchThrowsWhenPayloadIdentityDisagreesWithColumns() async throws {
        let container = try PersistenceContainerFactory.makeContainer(inMemory: true)
        let context = ModelContext(container)

        let columnTripPlanID = TripPlanID()
        let payloadTrip = try PersistenceFixtures.activeTrip(
            tripPlanID: TripPlanID(), // deliberately different from columnTripPlanID
            revisionID: TripPlanRevisionID()
        )
        let corruptedRecord = try ActiveTripRecord.makeRecord(from: payloadTrip)
        corruptedRecord.tripPlanID = columnTripPlanID.rawValue
        context.insert(corruptedRecord)
        try context.save()

        let store = PersistenceStore(modelContainer: container)
        do {
            _ = try await store.fetchActiveTrip(forPlan: columnTripPlanID)
            Issue.record("Expected fetchActiveTrip to throw on identity mismatch")
        } catch is PersistenceError {
            // expected
        }
    }
}
