import EVApplication
import EVCore
import EVDomain
import Foundation
import Testing
@testable import EVPersistence

/// The direct proof for the Codex-review-found gap: `ResumeActiveTripUseCase`
/// was previously only tested against in-memory fakes seeded directly with
/// final domain values, which never exercised real persistence encoding/
/// decoding or genuinely simulated process termination. This mirrors
/// `RestoreAfterRestartTests`'s established pattern exactly: save through a
/// first container/store, discard both, open a **second**, independently
/// constructed container/store at the same on-disk files, and only then run
/// the use case — the mechanical proof behind "App termination"/"Resume
/// after charging" in `docs/product/ACCEPTANCE_SCENARIOS.md`.
// See CloudKitSchemaLintTests.swift's `.serialized` comment for why every
// suite in this target uses it.
@Suite("ResumeActiveTripUseCase restart simulation", .serialized)
struct ResumeActiveTripUseCaseRestartTests {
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

    @Test func resumesAnActiveTripThroughAFreshContainerAtTheSameFiles() async throws {
        let urls = TempStoreURLs()
        let vehicleProfile = PersistenceFixtures.vehicleProfile()
        let plan = PersistenceFixtures.tripPlan(status: .active, headRevisionID: TripPlanRevisionID(), vehicleProfileID: vehicleProfile.id)
        let trip = try PersistenceFixtures.activeTrip(
            tripPlanID: plan.id,
            revisionID: plan.headRevisionID!,
            state: .driving(legIndex: 0),
            totalLegCount: 1
        )

        let firstContainer = try PersistenceContainerFactory.makeContainer(syncedStoreURL: urls.synced, localStoreURL: urls.local)
        let firstStore = PersistenceStore(modelContainer: firstContainer)
        try await firstStore.savePlan(plan)
        try await firstStore.save(trip)

        // No `firstContainer`/`firstStore` reference is kept alive past this
        // point — the fresh container below is the only thing read from,
        // genuinely simulating a relaunch rather than reusing a live
        // in-memory instance.
        let secondContainer = try PersistenceContainerFactory.makeContainer(syncedStoreURL: urls.synced, localStoreURL: urls.local)
        let secondStore = PersistenceStore(modelContainer: secondContainer)
        let session = ActiveTripSession()
        let useCase = ResumeActiveTripUseCase(tripPlans: secondStore, activeTrips: secondStore, session: session)

        let resumed = try await useCase.resume()

        #expect(resumed == trip)
        #expect(await session.currentTrip == trip)
    }

    @Test func noActivePlanAcrossARestartResumesNothing() async throws {
        let urls = TempStoreURLs()
        let vehicleProfile = PersistenceFixtures.vehicleProfile()
        let plan = PersistenceFixtures.tripPlan(status: .planned, headRevisionID: TripPlanRevisionID(), vehicleProfileID: vehicleProfile.id)

        let firstContainer = try PersistenceContainerFactory.makeContainer(syncedStoreURL: urls.synced, localStoreURL: urls.local)
        let firstStore = PersistenceStore(modelContainer: firstContainer)
        try await firstStore.savePlan(plan)

        let secondContainer = try PersistenceContainerFactory.makeContainer(syncedStoreURL: urls.synced, localStoreURL: urls.local)
        let secondStore = PersistenceStore(modelContainer: secondContainer)
        let session = ActiveTripSession()
        let useCase = ResumeActiveTripUseCase(tripPlans: secondStore, activeTrips: secondStore, session: session)

        let resumed = try await useCase.resume()

        #expect(resumed == nil)
        #expect(await session.currentTrip == nil)
    }
}
