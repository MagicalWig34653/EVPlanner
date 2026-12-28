import EVCore
import Foundation
import Testing
@testable import EVDomain

@Suite("TripCheckpoint")
struct TripCheckpointTests {
    @Test func generatedIDsAreDistinct() {
        let base = (
            tripPlanID: TripPlanID(),
            activeTripID: ActiveTripID(),
            revisionID: TripPlanRevisionID(),
            recordedAt: Date(timeIntervalSince1970: 0)
        )
        let first = TripCheckpoint(
            tripPlanID: base.tripPlanID,
            activeTripID: base.activeTripID,
            revisionID: base.revisionID,
            state: .preparing,
            recordedAt: base.recordedAt
        )
        let second = TripCheckpoint(
            tripPlanID: base.tripPlanID,
            activeTripID: base.activeTripID,
            revisionID: base.revisionID,
            state: .preparing,
            recordedAt: base.recordedAt
        )
        #expect(first.id != second.id)
    }

    // Round-trips every case shape at least once, including the two cases with
    // associated values, since those are the ones a naive Codable conformance
    // could plausibly get wrong.
    @Test(arguments: [
        ActiveTrip.State.preparing,
        .driving(legIndex: 2),
        .approachingCharger(stopID: ChargingStopID(), legIndex: 2),
        .charging(stopID: ChargingStopID(), legIndex: 2),
        .paused(resuming: .driving(legIndex: 2)),
        .arrived,
        .abandoned,
    ])
    func codableRoundTripPreservesEveryField(state: ActiveTrip.State) throws {
        let original = TripCheckpoint(
            tripPlanID: TripPlanID(),
            activeTripID: ActiveTripID(),
            revisionID: TripPlanRevisionID(),
            state: state,
            recordedAt: Date(timeIntervalSince1970: 1_700_000_000)
        )

        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(TripCheckpoint.self, from: data)

        #expect(decoded == original)
    }
}
