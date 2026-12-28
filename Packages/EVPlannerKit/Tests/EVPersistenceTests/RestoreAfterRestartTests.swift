import EVCore
import EVDomain
import Foundation
import Testing
@testable import EVPersistence

/// `07-TESTING-STRATEGY.md`'s "Persistence restoration tests": save →
/// simulate process termination (a **fresh** `ModelContainer` pointed at the
/// same on-disk files, not the same in-memory instance) → load → assert full
/// field equality. This is the mechanical proof behind "App termination" and
/// "Resume after charging" in `docs/product/ACCEPTANCE_SCENARIOS.md`.
// See CloudKitSchemaLintTests.swift's `.serialized` comment for why every
// suite in this target uses it.
@Suite("Restore after simulated process termination", .serialized)
struct RestoreAfterRestartTests {
    private struct TempStoreURLs {
        let synced: URL
        let local: URL

        init() {
            let directory = FileManager.default.temporaryDirectory
                .appendingPathComponent("EVPersistenceTests-\(UUID().uuidString)", isDirectory: true)
            try! FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            synced = directory.appendingPathComponent("Synced.store")
            local = directory.appendingPathComponent("Local.store")
        }
    }

    @Test func syncedAggregatesSurviveAFreshContainerAtTheSameFiles() async throws {
        let urls = TempStoreURLs()

        let firstContainer = try PersistenceContainerFactory.makeContainer(syncedStoreURL: urls.synced, localStoreURL: urls.local)
        let firstStore = PersistenceStore(modelContainer: firstContainer)

        let vehicleProfile = PersistenceFixtures.vehicleProfile()
        let plan = PersistenceFixtures.tripPlan(status: .planned, headRevisionID: nil, vehicleProfileID: vehicleProfile.id)
        let revision = try PersistenceFixtures.tripPlanRevision(planID: plan.id, vehicleProfileID: vehicleProfile.id)
        let checkpoint = PersistenceFixtures.tripCheckpoint(
            tripPlanID: plan.id,
            activeTripID: ActiveTripID(),
            revisionID: revision.id
        )

        try await firstStore.save(vehicleProfile)
        try await firstStore.savePlan(plan)
        try await firstStore.appendRevision(revision)
        try await firstStore.save(checkpoint)

        // No `firstContainer`/`firstStore` reference is kept alive past this
        // point — the fresh container below is the only thing read from.
        let secondContainer = try PersistenceContainerFactory.makeContainer(syncedStoreURL: urls.synced, localStoreURL: urls.local)
        let secondStore = PersistenceStore(modelContainer: secondContainer)

        #expect(try await secondStore.fetch(id: vehicleProfile.id) == vehicleProfile)
        #expect(try await secondStore.fetchPlan(id: plan.id) == plan)
        #expect(try await secondStore.fetchRevision(id: revision.id) == revision)
        #expect(try await secondStore.fetchLatest(forPlan: plan.id) == checkpoint)
    }

    @Test func activeTripInTheLocalStoreSurvivesAFreshContainerAtTheSameFile() async throws {
        let urls = TempStoreURLs()

        let firstContainer = try PersistenceContainerFactory.makeContainer(syncedStoreURL: urls.synced, localStoreURL: urls.local)
        let firstStore = PersistenceStore(modelContainer: firstContainer)
        let trip = try PersistenceFixtures.activeTrip(
            tripPlanID: TripPlanID(),
            revisionID: TripPlanRevisionID(),
            state: .approachingCharger(stopID: ChargingStopID(), legIndex: 0),
            totalLegCount: 2
        )
        try await firstStore.save(trip)

        let secondContainer = try PersistenceContainerFactory.makeContainer(syncedStoreURL: urls.synced, localStoreURL: urls.local)
        let secondStore = PersistenceStore(modelContainer: secondContainer)

        #expect(try await secondStore.fetch(id: trip.id) == trip)
    }
}
