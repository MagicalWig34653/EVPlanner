import EVCore
import Foundation
import Testing
@testable import EVDomain

@Suite("ActiveTrip starting and state transitions")
struct ActiveTripTests {
    private func makePlan(status: TripPlan.Status, headRevisionID: TripPlanRevisionID?) -> TripPlan {
        TripPlan(
            id: TripPlanID(),
            status: status,
            isFavorite: false,
            headRevisionID: headRevisionID,
            vehicleProfileID: VehicleProfileID(),
            createdAt: Date(timeIntervalSince1970: 0),
            updatedAt: Date(timeIntervalSince1970: 0)
        )
    }

    /// Every call site below passes a `state`/`totalLegCount` pair that is
    /// valid by construction (that's what's under test), so `try!` is safe
    /// here; a genuinely invalid pair is exercised explicitly in
    /// `ActiveTripValidationTests.swift`.
    private func makeTrip(state: ActiveTrip.State, totalLegCount: Int = 3) -> ActiveTrip {
        try! ActiveTrip(
            id: ActiveTripID(),
            tripPlanID: TripPlanID(),
            revisionID: TripPlanRevisionID(),
            state: state,
            totalLegCount: totalLegCount,
            pendingRevisionID: nil
        )
    }

    // MARK: starting(from:) — the "no headRevisionID" / "no legs" forbidden cases from 03-DOMAIN-MODEL.md.

    @Test func startingFromPlannedPlanWithHeadRevisionSucceeds() throws {
        let revisionID = TripPlanRevisionID()
        let plan = makePlan(status: .planned, headRevisionID: revisionID)
        let trip = try ActiveTrip.starting(from: plan, totalLegCount: 3)
        #expect(trip.tripPlanID == plan.id)
        #expect(trip.revisionID == revisionID)
        #expect(trip.state == .preparing)
        #expect(trip.totalLegCount == 3)
        #expect(trip.pendingRevisionID == nil)
    }

    @Test func startingFromPlanWithoutHeadRevisionThrows() {
        let plan = makePlan(status: .planned, headRevisionID: nil)
        #expect(throws: ActiveTrip.StartError.noHeadRevision) {
            try ActiveTrip.starting(from: plan, totalLegCount: 3)
        }
    }

    @Test(arguments: [0, -1])
    func startingWithNonPositiveLegCountThrows(totalLegCount: Int) {
        let plan = makePlan(status: .planned, headRevisionID: TripPlanRevisionID())
        #expect(throws: ActiveTrip.StartError.invalidLegCount(totalLegCount)) {
            try ActiveTrip.starting(from: plan, totalLegCount: totalLegCount)
        }
    }

    @Test(arguments: [TripPlan.Status.draft, .active, .completed, .archived])
    func startingFromNonPlannedPlanThrows(status: TripPlan.Status) {
        let plan = makePlan(status: status, headRevisionID: TripPlanRevisionID())
        do {
            _ = try ActiveTrip.starting(from: plan, totalLegCount: 3)
            Issue.record("expected starting from \(status) to throw")
        } catch {
            #expect(error == .planNotPlanned(status: status))
        }
    }

    // MARK: Named allowed-transition tests (readable documentation cases;
    // the exhaustive sweep below is the actual safety net).

    @Test func preparingToFirstLeg() throws {
        let trip = makeTrip(state: .preparing)
        let result = try trip.transitioning(to: .driving(legIndex: 0))
        #expect(result.state == .driving(legIndex: 0))
    }

    @Test func drivingToApproachingChargerToChargingToNextLeg() throws {
        let stopID = ChargingStopID()
        let driving = makeTrip(state: .driving(legIndex: 0))
        let approaching = try driving.transitioning(to: .approachingCharger(stopID: stopID, legIndex: 0))
        #expect(approaching.state == .approachingCharger(stopID: stopID, legIndex: 0))
        let charging = try approaching.transitioning(to: .charging(stopID: stopID, legIndex: 0))
        #expect(charging.state == .charging(stopID: stopID, legIndex: 0))
        let nextLeg = try charging.transitioning(to: .driving(legIndex: 1))
        #expect(nextLeg.state == .driving(legIndex: 1))
    }

    @Test func drivingLastLegArrivesDirectly() throws {
        let trip = makeTrip(state: .driving(legIndex: 2), totalLegCount: 3)
        let arrived = try trip.transitioning(to: .arrived)
        #expect(arrived.state == .arrived)
    }

    @Test func chargingLastStopArrivesDirectly() throws {
        let stopID = ChargingStopID()
        let trip = makeTrip(state: .charging(stopID: stopID, legIndex: 2), totalLegCount: 3)
        let arrived = try trip.transitioning(to: .arrived)
        #expect(arrived.state == .arrived)
    }

    @Test func pauseAndResumePreservesExactPriorState() throws {
        for original in [
            ActiveTrip.State.driving(legIndex: 1),
            .approachingCharger(stopID: ChargingStopID(), legIndex: 1),
            .charging(stopID: ChargingStopID(), legIndex: 1),
        ] {
            let trip = makeTrip(state: original)
            guard let pausable = ActiveTrip.PausableState(state: original) else {
                Issue.record("expected \(original) to be pausable")
                continue
            }
            let paused = try trip.transitioning(to: .paused(resuming: pausable))
            #expect(paused.state == .paused(resuming: pausable))
            let resumed = try paused.transitioning(to: original)
            #expect(resumed.state == original)
        }
    }

    @Test func pausedCanAbandon() throws {
        let trip = makeTrip(state: .paused(resuming: .driving(legIndex: 0)))
        let abandoned = try trip.transitioning(to: .abandoned)
        #expect(abandoned.state == .abandoned)
    }

    // MARK: Bugs a Codex review found in an earlier version of this type —
    // regression tests for both fixed High findings.

    @Test func approachingChargerCannotEnterChargingAtADifferentStop() {
        let stopA = ChargingStopID()
        let stopB = ChargingStopID()
        let trip = makeTrip(state: .approachingCharger(stopID: stopA, legIndex: 0))
        expectForbidden(trip, to: .charging(stopID: stopB, legIndex: 0))
    }

    @Test func approachingChargerCannotEnterChargingAtADifferentLeg() {
        let stopID = ChargingStopID()
        let trip = makeTrip(state: .approachingCharger(stopID: stopID, legIndex: 0))
        expectForbidden(trip, to: .charging(stopID: stopID, legIndex: 1))
    }

    @Test func chargingCannotSkipOrRepeatLegsWhenDeparting() {
        let stopID = ChargingStopID()
        let trip = makeTrip(state: .charging(stopID: stopID, legIndex: 0), totalLegCount: 4)
        expectForbidden(trip, to: .driving(legIndex: 0)) // repeat
        expectForbidden(trip, to: .driving(legIndex: 2)) // skip
        expectForbidden(trip, to: .driving(legIndex: 3)) // skip further
    }

    @Test func nonLastLegCannotArriveDirectly() {
        expectForbidden(makeTrip(state: .driving(legIndex: 0), totalLegCount: 3), to: .arrived)
        expectForbidden(makeTrip(state: .driving(legIndex: 1), totalLegCount: 3), to: .arrived)
    }

    @Test func nonLastStopCannotArriveDirectlyFromCharging() {
        let stopID = ChargingStopID()
        expectForbidden(makeTrip(state: .charging(stopID: stopID, legIndex: 0), totalLegCount: 3), to: .arrived)
    }

    @Test func chargingCannotAdvanceBeyondTotalLegCount() {
        let stopID = ChargingStopID()
        let trip = makeTrip(state: .charging(stopID: stopID, legIndex: 2), totalLegCount: 3) // last leg is 2
        expectForbidden(trip, to: .driving(legIndex: 3))
    }

    // MARK: Forbidden transitions — explicit, per 03-DOMAIN-MODEL.md.

    private func expectForbidden(_ trip: ActiveTrip, to target: ActiveTrip.State) {
        do {
            _ = try trip.transitioning(to: target)
            Issue.record("expected \(trip.state) -> \(target) to throw")
        } catch {
            #expect(error == .forbidden(from: trip.state, to: target))
        }
    }

    @Test func abandonedIsTerminal() {
        let trip = makeTrip(state: .abandoned)
        for target in Self.stateUniverse(totalLegCount: 3) {
            expectForbidden(trip, to: target)
        }
    }

    @Test func arrivedIsTerminal() {
        let trip = makeTrip(state: .arrived)
        for target in Self.stateUniverse(totalLegCount: 3) {
            expectForbidden(trip, to: target)
        }
    }

    @Test func drivingCannotSkipApproachingChargerToReachCharging() {
        let trip = makeTrip(state: .driving(legIndex: 0))
        expectForbidden(trip, to: .charging(stopID: ChargingStopID(), legIndex: 0))
    }

    @Test func preparingCannotStartAnyLegOtherThanZero() {
        let trip = makeTrip(state: .preparing)
        expectForbidden(trip, to: .driving(legIndex: 1))
    }

    @Test func preparingCannotJumpAheadOfDriving() {
        let trip = makeTrip(state: .preparing)
        expectForbidden(trip, to: .approachingCharger(stopID: ChargingStopID(), legIndex: 0))
        expectForbidden(trip, to: .charging(stopID: ChargingStopID(), legIndex: 0))
        expectForbidden(trip, to: .arrived)
    }

    @Test func pauseMustCaptureTheExactPriorState() {
        // Paused while driving leg 0, but the resume target claims leg 1 —
        // must not silently accept a mismatched capture.
        let trip = makeTrip(state: .driving(legIndex: 0))
        expectForbidden(trip, to: .paused(resuming: .driving(legIndex: 1)))
    }

    @Test func resumeMustReturnToExactlyTheCapturedState() {
        let trip = makeTrip(state: .paused(resuming: .driving(legIndex: 0)))
        expectForbidden(trip, to: .driving(legIndex: 1))
        expectForbidden(trip, to: .approachingCharger(stopID: ChargingStopID(), legIndex: 0))
    }

    @Test func approachingChargerCannotReturnToDriving() {
        let trip = makeTrip(state: .approachingCharger(stopID: ChargingStopID(), legIndex: 0))
        expectForbidden(trip, to: .driving(legIndex: 0))
    }

    // MARK: Exhaustive sweep over a representative state universe, checked
    // against an independently-written oracle (not the production
    // `isAllowed` implementation) — a Codex review of an earlier version of
    // this suite found the hand-picked cases above didn't happen to cover
    // the cross-stop/cross-leg bugs regression-tested individually above;
    // this sweep is the safety net against the same class of gap recurring.

    private static let stopA = ChargingStopID()
    private static let stopB = ChargingStopID()
    private static let totalLegCountForSweep = 3
    private static let lastLegIndexForSweep = totalLegCountForSweep - 1

    private static func stateUniverse(totalLegCount: Int) -> [ActiveTrip.State] {
        let last = totalLegCount - 1
        return [
            .preparing,
            .driving(legIndex: 0), .driving(legIndex: 1), .driving(legIndex: last),
            .approachingCharger(stopID: stopA, legIndex: 0),
            .approachingCharger(stopID: stopA, legIndex: 1),
            .approachingCharger(stopID: stopB, legIndex: 0),
            .approachingCharger(stopID: stopA, legIndex: last),
            .charging(stopID: stopA, legIndex: 0),
            .charging(stopID: stopA, legIndex: 1),
            .charging(stopID: stopB, legIndex: 0),
            .charging(stopID: stopA, legIndex: last),
            .paused(resuming: .driving(legIndex: 0)),
            .paused(resuming: .approachingCharger(stopID: stopA, legIndex: 0)),
            .paused(resuming: .charging(stopID: stopA, legIndex: 0)),
            .arrived,
            .abandoned,
        ]
    }

    /// Independent oracle mirroring `03-DOMAIN-MODEL.md`'s diagram directly
    /// — deliberately not calling `ActiveTrip`'s own `isAllowed`, so a bug
    /// reintroduced into the production implementation can't also be
    /// reintroduced identically here.
    private static func independentlyExpectedAllowed(from: ActiveTrip.State, to: ActiveTrip.State, totalLegCount: Int) -> Bool {
        let lastLegIndex = totalLegCount - 1
        if from == .abandoned || from == .arrived { return false }
        if to == .abandoned { return true }

        switch (from, to) {
        case (.preparing, .driving(let legIndex)):
            return legIndex == 0
        case (.driving(let legIndex), .approachingCharger(_, let approachLeg)):
            return approachLeg == legIndex
        case (.approachingCharger(let approachStop, let approachLeg), .charging(let chargingStop, let chargingLeg)):
            return approachStop == chargingStop && approachLeg == chargingLeg
        case (.charging(_, let legIndex), .driving(let nextLeg)):
            return nextLeg == legIndex + 1 && nextLeg <= lastLegIndex
        case (.charging(_, let legIndex), .arrived):
            return legIndex == lastLegIndex
        case (.driving(let legIndex), .arrived):
            return legIndex == lastLegIndex
        case (.driving(let legIndex), .paused(let resuming)):
            return resuming == .driving(legIndex: legIndex)
        case (.approachingCharger(let stopID, let legIndex), .paused(let resuming)):
            return resuming == .approachingCharger(stopID: stopID, legIndex: legIndex)
        case (.charging(let stopID, let legIndex), .paused(let resuming)):
            return resuming == .charging(stopID: stopID, legIndex: legIndex)
        case (.paused(let resuming), _):
            return to == resuming.asState
        default:
            return false
        }
    }

    @Test func exhaustiveSweepMatchesIndependentOracle() {
        let totalLegCount = Self.totalLegCountForSweep
        let universe = Self.stateUniverse(totalLegCount: totalLegCount)
        for from in universe {
            for to in universe {
                let trip = makeTrip(state: from, totalLegCount: totalLegCount)
                let expected = Self.independentlyExpectedAllowed(from: from, to: to, totalLegCount: totalLegCount)
                do {
                    let result = try trip.transitioning(to: to)
                    #expect(expected, "unexpectedly allowed \(from) -> \(to), got \(result.state)")
                } catch {
                    #expect(!expected, "unexpectedly forbidden \(from) -> \(to)")
                    #expect(error == .forbidden(from: from, to: to))
                }
            }
        }
    }
}
