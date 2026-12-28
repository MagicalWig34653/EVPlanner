import EVApplication
import EVCore
import EVDomain
import Foundation
import Testing
@testable import EVPersistence

/// The whole life of a trip against the real on-disk store: start, end,
/// relaunch, start again.
// See CloudKitSchemaLintTests.swift's `.serialized` comment.
@Suite("Trip lifecycle across relaunches", .serialized)
struct TripLifecycleRestartTests {
    @Test func twoEndedTripsLeaveNothingToResume() async throws {
        let app = try App()
        let first = try await app.plannedTrip()
        let second = try await app.plannedTrip()

        _ = try await app.start.start(planID: first)
        _ = try await app.record.record(newState: .abandoned, progress: nil, recordedAt: .now)
        await app.session.clear()

        _ = try await app.start.start(planID: second)
        _ = try await app.record.record(newState: .driving(legIndex: 0), progress: nil, recordedAt: .now)
        _ = try await app.record.record(newState: .arrived, progress: nil, recordedAt: .now)
        await app.session.clear()

        let relaunched = try App(at: app.directory)
        #expect(try await relaunched.resume.resume() == nil)
        #expect(try await relaunched.status(of: first) == .completed)
        #expect(try await relaunched.status(of: second) == .completed)

        let third = try await relaunched.plannedTrip()
        _ = try await relaunched.start.start(planID: third)
    }

    /// Data written by earlier builds: ended trips whose plans stayed active.
    @Test func endedTripsLeftActiveAreCompletedOnLoad() async throws {
        let app = try App()
        let abandoned = try await app.legacyActivePlan(state: .abandoned)
        let arrived = try await app.legacyActivePlan(state: .arrived)
        let withoutTrip = try await app.legacyActivePlan(state: nil)

        #expect(try await app.resume.resume() == nil)
        for plan in [abandoned, arrived, withoutTrip] {
            #expect(try await app.status(of: plan) == .completed)
        }
    }

    @Test func ofSeveralRunningTripsOnlyTheNewestIsResumed() async throws {
        let app = try App()
        let older = try await app.legacyActivePlan(state: .driving(legIndex: 0), createdAt: Date(timeIntervalSince1970: 1_700_000_000))
        let newer = try await app.legacyActivePlan(state: .driving(legIndex: 0), createdAt: Date(timeIntervalSince1970: 1_800_000_000))

        #expect(try await app.resume.resume()?.tripPlanID == newer)
        #expect(try await app.status(of: older) == .completed)
        #expect(try await app.status(of: newer) == .active)
    }

    @Test func aRunningTripBlocksASecondStart() async throws {
        let app = try App()
        let first = try await app.plannedTrip()
        let second = try await app.plannedTrip()
        _ = try await app.start.start(planID: first)

        await #expect(throws: StartNavigationUseCase.StartNavigationError.self) {
            _ = try await app.start.start(planID: second)
        }
        #expect(try await app.status(of: second) == .planned)
    }

    @Test func ofTwoSimultaneousStartsOnlyOneWins() async throws {
        let app = try App()
        let first = try await app.plannedTrip()
        let second = try await app.plannedTrip()
        let start = app.start

        async let one = try? start.start(planID: first)
        async let two = try? start.start(planID: second)
        let started = await [one, two].compactMap { $0 }

        #expect(started.count == 1)
    }

    private struct App {
        let directory: URL
        let store: PersistenceStore
        let session = ActiveTripSession()

        init(at directory: URL? = nil) throws {
            let directory = directory ?? FileManager.default.temporaryDirectory
                .appendingPathComponent("EVPersistenceTests-\(UUID().uuidString)", isDirectory: true)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            self.directory = directory
            store = PersistenceStore(modelContainer: try PersistenceContainerFactory.makeContainer(
                syncedStoreURL: directory.appendingPathComponent("Synced.store"),
                localStoreURL: directory.appendingPathComponent("Local.store")
            ))
        }

        var start: StartNavigationUseCase { StartNavigationUseCase(tripPlans: store, transitions: store, session: session) }
        var record: RecordCheckpointUseCase { RecordCheckpointUseCase(tripPlans: store, transitions: store, session: session) }
        var resume: ResumeActiveTripUseCase { ResumeActiveTripUseCase(tripPlans: store, activeTrips: store, session: session) }

        func status(of id: TripPlanID) async throws -> TripPlan.Status? {
            try await store.fetchPlan(id: id)?.status
        }

        func plannedTrip() async throws -> TripPlanID {
            let planID = TripPlanID()
            let revisionID = TripPlanRevisionID()
            let polyline = Polyline(coordinates: [Coordinate(latitude: 52, longitude: 13), Coordinate(latitude: 53, longitude: 13)])
            try await store.appendRevision(TripPlanRevision(
                id: revisionID, planID: planID, revisionNumber: 1, parentRevisionID: nil,
                createdAt: .now, reason: .initialPlan, vehicleProfileID: VehicleProfileID(),
                constraint: PlannerConstraint(reserve: StateOfCharge(percentage: 10)),
                route: RouteCandidate(
                    polyline: polyline,
                    segments: [RouteSegment(polyline: polyline, distance: .kilometers(100), expectedSpeed: .kilometersPerHour(100))],
                    expectedTravelTime: .seconds(3_600), trafficAware: true
                ),
                optimizerResult: StopOptimizer.Result(plan: [], infeasible: false, facts: [])
            ))
            try await store.savePlan(PersistenceFixtures.tripPlan(id: planID, status: .planned, headRevisionID: revisionID))
            return planID
        }

        func legacyActivePlan(state: ActiveTrip.State?, createdAt: Date = .now) async throws -> TripPlanID {
            let plan = TripPlan(
                id: TripPlanID(), status: .active, isFavorite: false, headRevisionID: TripPlanRevisionID(),
                vehicleProfileID: VehicleProfileID(), createdAt: createdAt, updatedAt: createdAt
            )
            try await store.savePlan(plan)
            if let state {
                try await store.save(PersistenceFixtures.activeTrip(tripPlanID: plan.id, revisionID: plan.headRevisionID!, state: state))
            }
            return plan.id
        }
    }
}
