import EVApplication
import EVCore
import EVDomain
import Foundation
import Testing

@Suite("ActiveTripSession")
struct ActiveTripSessionTests {
    @Test func installSetsStateAndNotifiesSubscriber() async throws {
        let session = ActiveTripSession()
        var iterator = await session.updates().makeAsyncIterator()
        #expect(await iterator.next() == ActiveTripSession.Snapshot(trip: nil, progress: nil))

        let trip = try makeTrip(state: .preparing)
        let progress = makeProgress()
        await session.install(trip, progress: progress)

        #expect(await session.currentTrip == trip)
        #expect(await session.currentProgress == progress)
        #expect(await iterator.next() == ActiveTripSession.Snapshot(trip: trip, progress: progress))
    }

    @Test func freshSubscriberImmediatelyReceivesAlreadyInstalledTrip() async throws {
        let session = ActiveTripSession()
        let trip = try makeTrip(state: .preparing)
        await session.install(trip)

        var iterator = await session.updates().makeAsyncIterator()

        #expect(await iterator.next() == ActiveTripSession.Snapshot(trip: trip, progress: nil))
    }

    @Test func updateChangesTripAndNotifiesExistingSubscriber() async throws {
        let session = ActiveTripSession()
        let initial = try makeTrip(state: .preparing)
        await session.install(initial)
        var iterator = await session.updates().makeAsyncIterator()
        #expect(await iterator.next() == ActiveTripSession.Snapshot(trip: initial, progress: nil))

        let updated = try initial.transitioning(to: .driving(legIndex: 0))
        await session.update(trip: updated, progress: nil)

        #expect(await session.currentTrip == updated)
        #expect(await iterator.next() == ActiveTripSession.Snapshot(trip: updated, progress: nil))
    }

    @Test func nilUpdateProgressPreservesInstalledProgress() async throws {
        let session = ActiveTripSession()
        let initial = try makeTrip(state: .preparing)
        let progress = makeProgress()
        await session.install(initial, progress: progress)
        let updated = try initial.transitioning(to: .driving(legIndex: 0))

        await session.update(trip: updated, progress: nil)

        #expect(await session.currentProgress == progress)
    }

    @Test func clearResetsStateAndStreamsNil() async throws {
        let session = ActiveTripSession()
        let trip = try makeTrip(state: .preparing)
        await session.install(trip, progress: makeProgress())
        var iterator = await session.updates().makeAsyncIterator()
        #expect(await iterator.next() == ActiveTripSession.Snapshot(trip: trip, progress: makeProgress()))

        await session.clear()

        #expect(await session.currentTrip == nil)
        #expect(await session.currentProgress == nil)
        #expect(await iterator.next() == ActiveTripSession.Snapshot(trip: nil, progress: nil))
    }

    /// The direct proof for the Codex-review-found trip/progress coherence
    /// gap: a subscriber that read `currentTrip` and `currentProgress`
    /// through two SEPARATE actor calls could observe a trip event paired
    /// with progress from a LATER update. Streaming one combined
    /// `Snapshot` per mutation means every emitted value is internally
    /// consistent — the trip and progress always came from the same
    /// `install`/`update` call.
    @Test func eachSnapshotPairsTheTripWithProgressFromTheSameUpdate() async throws {
        let session = ActiveTripSession()
        var iterator = await session.updates().makeAsyncIterator()
        #expect(await iterator.next() == ActiveTripSession.Snapshot(trip: nil, progress: nil))

        let trip = try makeTrip(state: .preparing)
        let firstProgress = makeProgress()
        await session.install(trip, progress: firstProgress)
        let firstSnapshot = await iterator.next()
        #expect(firstSnapshot?.trip == trip)
        #expect(firstSnapshot?.progress == firstProgress)

        let secondProgress = NavigationProgress(
            currentCoordinate: Coordinate(latitude: 10, longitude: 10),
            distanceRemaining: .kilometers(1), estimatedTimeRemaining: .seconds(60),
            currentStateOfCharge: StateOfCharge(percentage: 10),
            updatedAt: Date(timeIntervalSince1970: 1_800_000_500)
        )
        await session.update(trip: trip, progress: secondProgress)
        let secondSnapshot = await iterator.next()
        #expect(secondSnapshot?.trip == trip)
        #expect(secondSnapshot?.progress == secondProgress, "Must never still show the first update's progress")
    }

    @Test func expectedUpdateSucceedsAndUnexpectedUpdateThrowsWithoutMutating() async throws {
        let session = ActiveTripSession()
        let initial = try makeTrip(state: .preparing)
        await session.install(initial)
        let updated = try initial.transitioning(to: .driving(legIndex: 0))

        let somebodyElse = try initial.transitioning(to: .driving(legIndex: 0))
        await session.update(trip: somebodyElse, progress: nil)

        await #expect(throws: ActiveTripSession.UpdateError.staleTrip) {
            try await session.update(expecting: initial, trip: updated, progress: nil)
        }
        #expect(await session.currentTrip == somebodyElse, "A stale expectation must never overwrite the current trip")

        try await session.update(expecting: somebodyElse, trip: updated, progress: nil)
        #expect(await session.currentTrip == updated)
    }

    @Test func simultaneousSubscribersBothReceiveEveryUpdate() async throws {
        let session = ActiveTripSession()
        var first = await session.updates().makeAsyncIterator()
        var second = await session.updates().makeAsyncIterator()
        #expect(await first.next() == ActiveTripSession.Snapshot(trip: nil, progress: nil))
        #expect(await second.next() == ActiveTripSession.Snapshot(trip: nil, progress: nil))

        let preparing = try makeTrip(state: .preparing)
        await session.install(preparing)
        let driving = try preparing.transitioning(to: .driving(legIndex: 0))
        await session.update(trip: driving, progress: nil)

        #expect(await first.next() == ActiveTripSession.Snapshot(trip: preparing, progress: nil))
        #expect(await first.next() == ActiveTripSession.Snapshot(trip: driving, progress: nil))
        #expect(await second.next() == ActiveTripSession.Snapshot(trip: preparing, progress: nil))
        #expect(await second.next() == ActiveTripSession.Snapshot(trip: driving, progress: nil))
    }

    @Test func cancellingOneSubscriberDoesNotDisruptAnother() async throws {
        let session = ActiveTripSession()
        let cancelledStream = await session.updates()
        let cancelledConsumer = Task {
            for await _ in cancelledStream {}
        }
        var surviving = await session.updates().makeAsyncIterator()
        #expect(await surviving.next() == ActiveTripSession.Snapshot(trip: nil, progress: nil))

        cancelledConsumer.cancel()
        await Task.yield()

        let trip = try makeTrip(state: .preparing)
        await session.install(trip)

        #expect(await surviving.next() == ActiveTripSession.Snapshot(trip: trip, progress: nil))
    }

    private func makeTrip(state: ActiveTrip.State) throws -> ActiveTrip {
        try ActiveTrip(
            id: ActiveTripID(),
            tripPlanID: TripPlanID(),
            revisionID: TripPlanRevisionID(),
            state: state,
            totalLegCount: 1,
            pendingRevisionID: nil
        )
    }

    private func makeProgress() -> NavigationProgress {
        NavigationProgress(
            currentCoordinate: Coordinate(latitude: 52.52, longitude: 13.405),
            distanceRemaining: .kilometers(42),
            estimatedTimeRemaining: .seconds(1_800),
            currentStateOfCharge: StateOfCharge(percentage: 64),
            updatedAt: Date(timeIntervalSince1970: 1_800_000_000)
        )
    }
}
