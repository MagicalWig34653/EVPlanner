import EVCore
import EVDomain
import Foundation
import Testing
@testable import EVPersistence

// See CloudKitSchemaLintTests.swift's `.serialized` comment for why every
// suite in this target uses it.
@Suite("TripPlan persistence roundtrip", .serialized)
struct TripPlanRoundtripTests {
    @Test func saveThenFetchReturnsEqualValue() async throws {
        let store = PersistenceStore(modelContainer: try PersistenceContainerFactory.makeContainer(inMemory: true))
        let plan = PersistenceFixtures.tripPlan(status: .planned, headRevisionID: TripPlanRevisionID())

        try await store.savePlan(plan)
        let fetched = try await store.fetchPlan(id: plan.id)

        #expect(fetched == plan)
    }

    @Test func saveTwiceUpdatesInPlaceRatherThanDuplicating() async throws {
        let store = PersistenceStore(modelContainer: try PersistenceContainerFactory.makeContainer(inMemory: true))
        let plan = PersistenceFixtures.tripPlan(status: .draft)
        try await store.savePlan(plan)

        let planned = try plan.transitioning(to: .planned)
        try await store.savePlan(planned)

        let all = try await store.fetchAllPlans()
        #expect(all.count == 1)
        #expect(all.first?.status == .planned)
    }

    @Test func deletePlanRemovesTheRecord() async throws {
        let store = PersistenceStore(modelContainer: try PersistenceContainerFactory.makeContainer(inMemory: true))
        let plan = PersistenceFixtures.tripPlan()
        try await store.savePlan(plan)

        try await store.deletePlan(id: plan.id)

        #expect(try await store.fetchPlan(id: plan.id) == nil)
    }

    @Test func headRevisionIDNilRoundTripsAsNil() async throws {
        let store = PersistenceStore(modelContainer: try PersistenceContainerFactory.makeContainer(inMemory: true))
        let plan = PersistenceFixtures.tripPlan(headRevisionID: nil)

        try await store.savePlan(plan)
        let fetched = try await store.fetchPlan(id: plan.id)

        #expect(fetched?.headRevisionID == nil)
    }
}
