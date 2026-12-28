import EVCore
import Foundation
import Testing
@testable import EVDomain

@Suite("ActiveTrip construction and decoding validation")
struct ActiveTripValidationTests {
    private func makeTrip(state: ActiveTrip.State, totalLegCount: Int) throws -> ActiveTrip {
        try ActiveTrip(
            id: ActiveTripID(),
            tripPlanID: TripPlanID(),
            revisionID: TripPlanRevisionID(),
            state: state,
            totalLegCount: totalLegCount,
            pendingRevisionID: nil
        )
    }

    @Test func nonPositiveTotalLegCountThrowsEvenForPreparing() {
        // .preparing carries no legIndex, but a trip with zero/negative legs
        // is still nonsensical and must be rejected, not silently accepted.
        #expect(throws: ActiveTrip.ValidationError.nonPositiveLegCount(0)) {
            try makeTrip(state: .preparing, totalLegCount: 0)
        }
        #expect(throws: ActiveTrip.ValidationError.nonPositiveLegCount(-1)) {
            try makeTrip(state: .preparing, totalLegCount: -1)
        }
    }

    @Test func negativeLegIndexThrows() {
        #expect(throws: ActiveTrip.ValidationError.legIndexOutOfBounds(-1, totalLegCount: 3)) {
            try makeTrip(state: .driving(legIndex: -1), totalLegCount: 3)
        }
    }

    @Test func legIndexAtOrBeyondTotalLegCountThrows() {
        #expect(throws: ActiveTrip.ValidationError.legIndexOutOfBounds(3, totalLegCount: 3)) {
            try makeTrip(state: .driving(legIndex: 3), totalLegCount: 3)
        }
    }

    @Test func outOfBoundsLegIndexThrowsForApproachingChargerAndCharging() {
        let stopID = ChargingStopID()
        #expect(throws: ActiveTrip.ValidationError.legIndexOutOfBounds(5, totalLegCount: 3)) {
            try makeTrip(state: .approachingCharger(stopID: stopID, legIndex: 5), totalLegCount: 3)
        }
        #expect(throws: ActiveTrip.ValidationError.legIndexOutOfBounds(5, totalLegCount: 3)) {
            try makeTrip(state: .charging(stopID: stopID, legIndex: 5), totalLegCount: 3)
        }
    }

    @Test func outOfBoundsLegIndexThrowsInsidePausedState() {
        let stopID = ChargingStopID()
        #expect(throws: ActiveTrip.ValidationError.legIndexOutOfBounds(9, totalLegCount: 3)) {
            try makeTrip(state: .paused(resuming: .driving(legIndex: 9)), totalLegCount: 3)
        }
        #expect(throws: ActiveTrip.ValidationError.legIndexOutOfBounds(9, totalLegCount: 3)) {
            try makeTrip(state: .paused(resuming: .approachingCharger(stopID: stopID, legIndex: 9)), totalLegCount: 3)
        }
        #expect(throws: ActiveTrip.ValidationError.legIndexOutOfBounds(9, totalLegCount: 3)) {
            try makeTrip(state: .paused(resuming: .charging(stopID: stopID, legIndex: 9)), totalLegCount: 3)
        }
    }

    @Test func lastValidLegIndexSucceeds() throws {
        let trip = try makeTrip(state: .driving(legIndex: 2), totalLegCount: 3)
        #expect(trip.state == .driving(legIndex: 2))
    }

    // MARK: Decoding — the actual gap a Codex review found: synthesized
    // Decodable would bypass `init`'s validation entirely.

    @Test func decodingAnOutOfBoundsLegIndexThrowsRatherThanSucceedingSilently() throws {
        // Start from a real, validly-encoded trip (so the ID/state JSON
        // shape is whatever the actual encoder produces, not a guess), then
        // corrupt just `totalLegCount` so the already-encoded `legIndex: 1`
        // falls out of bounds — the kind of malformed record that could
        // exist in a corrupted or cross-version-mismatched persisted store.
        let valid = try makeTrip(state: .driving(legIndex: 1), totalLegCount: 3)
        let validData = try JSONEncoder().encode(valid)
        var json = try #require(try JSONSerialization.jsonObject(with: validData) as? [String: Any])
        json["totalLegCount"] = 1
        let corruptedData = try JSONSerialization.data(withJSONObject: json)

        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(ActiveTrip.self, from: corruptedData)
        }
    }

    @Test func encodeDecodeRoundtripPreservesAValidTrip() throws {
        let original = try makeTrip(state: .driving(legIndex: 1), totalLegCount: 3)
        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(ActiveTrip.self, from: data)
        #expect(decoded.state == original.state)
        #expect(decoded.totalLegCount == original.totalLegCount)
        #expect(decoded.id == original.id)
    }
}
