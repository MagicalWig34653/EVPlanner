import EVCore
import Foundation
import Testing
@testable import EVDomain

@Suite("TripPlanRevision lineage validation")
struct TripPlanRevisionTests {
    private func makeConstraint() -> PlannerConstraint {
        PlannerConstraint(reserve: StateOfCharge(percentage: 10))
    }

    @Test func firstRevisionWithNoParentSucceeds() throws {
        let revision = try TripPlanRevision(
            id: TripPlanRevisionID(),
            planID: TripPlanID(),
            revisionNumber: 1,
            parentRevisionID: nil,
            createdAt: Date(timeIntervalSince1970: 0),
            reason: .initialPlan,
            vehicleProfileID: VehicleProfileID(),
            constraint: makeConstraint()
        )
        #expect(revision.revisionNumber == 1)
        #expect(revision.parentRevisionID == nil)
    }

    @Test func laterRevisionWithParentSucceeds() throws {
        let parentID = TripPlanRevisionID()
        let revision = try TripPlanRevision(
            id: TripPlanRevisionID(),
            planID: TripPlanID(),
            revisionNumber: 2,
            parentRevisionID: parentID,
            createdAt: Date(timeIntervalSince1970: 0),
            reason: .userEdit,
            vehicleProfileID: VehicleProfileID(),
            constraint: makeConstraint()
        )
        #expect(revision.parentRevisionID == parentID)
    }

    @Test func firstRevisionWithAParentThrows() {
        #expect(throws: TripPlanRevision.ValidationError.firstRevisionMustHaveNoParent) {
            try TripPlanRevision(
                id: TripPlanRevisionID(),
                planID: TripPlanID(),
                revisionNumber: 1,
                parentRevisionID: TripPlanRevisionID(),
                createdAt: Date(timeIntervalSince1970: 0),
                reason: .initialPlan,
                vehicleProfileID: VehicleProfileID(),
                constraint: makeConstraint()
            )
        }
    }

    @Test func laterRevisionWithoutAParentThrows() {
        #expect(throws: TripPlanRevision.ValidationError.laterRevisionMustHaveParent) {
            try TripPlanRevision(
                id: TripPlanRevisionID(),
                planID: TripPlanID(),
                revisionNumber: 2,
                parentRevisionID: nil,
                createdAt: Date(timeIntervalSince1970: 0),
                reason: .userEdit,
                vehicleProfileID: VehicleProfileID(),
                constraint: makeConstraint()
            )
        }
    }

    @Test(arguments: [0, -1, -5])
    func nonPositiveRevisionNumberThrows(revisionNumber: Int) {
        #expect(throws: TripPlanRevision.ValidationError.nonPositiveRevisionNumber(revisionNumber)) {
            try TripPlanRevision(
                id: TripPlanRevisionID(),
                planID: TripPlanID(),
                revisionNumber: revisionNumber,
                parentRevisionID: nil,
                createdAt: Date(timeIntervalSince1970: 0),
                reason: .initialPlan,
                vehicleProfileID: VehicleProfileID(),
                constraint: makeConstraint()
            )
        }
    }

    // MARK: Decoding — the gap a Codex review found: synthesized Decodable
    // would bypass `init`'s lineage validation entirely.

    @Test func decodingAFirstRevisionWithAParentThrowsRatherThanSucceedingSilently() throws {
        // Start from a real, validly-encoded revision (so the ID/date/enum
        // JSON shape is whatever the actual encoder produces, not a guess),
        // then corrupt just `revisionNumber` back to 1 while a
        // `parentRevisionID` is still present — the kind of malformed
        // record a cross-version-mismatched sync payload could produce.
        let valid = try TripPlanRevision(
            id: TripPlanRevisionID(),
            planID: TripPlanID(),
            revisionNumber: 2,
            parentRevisionID: TripPlanRevisionID(),
            createdAt: Date(timeIntervalSince1970: 0),
            reason: .userEdit,
            vehicleProfileID: VehicleProfileID(),
            constraint: makeConstraint()
        )
        let validData = try JSONEncoder().encode(valid)
        var json = try #require(try JSONSerialization.jsonObject(with: validData) as? [String: Any])
        json["revisionNumber"] = 1
        let corruptedData = try JSONSerialization.data(withJSONObject: json)

        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(TripPlanRevision.self, from: corruptedData)
        }
    }

    @Test func encodeDecodeRoundtripPreservesAValidRevision() throws {
        let original = try TripPlanRevision(
            id: TripPlanRevisionID(),
            planID: TripPlanID(),
            revisionNumber: 1,
            parentRevisionID: nil,
            createdAt: Date(timeIntervalSince1970: 0),
            reason: .initialPlan,
            vehicleProfileID: VehicleProfileID(),
            constraint: makeConstraint()
        )
        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(TripPlanRevision.self, from: data)
        #expect(decoded.id == original.id)
        #expect(decoded.revisionNumber == original.revisionNumber)
        #expect(decoded.parentRevisionID == original.parentRevisionID)
    }

    /// A revision encoded before Slice 9 (or via the memberwise `init`'s
    /// defaults) has no `route`/`optimizerResult`/`explanation`/`profile`
    /// keys at all — absent, not merely null. This must still decode
    /// successfully with every new field `nil`, mirroring the pattern
    /// `PlannerConstraint` already established for its own Slice 7 fields.
    @Test func decodingARevisionWithNoFrozenPlanKeysLeavesThemNil() throws {
        let original = try TripPlanRevision(
            id: TripPlanRevisionID(),
            planID: TripPlanID(),
            revisionNumber: 1,
            parentRevisionID: nil,
            createdAt: Date(timeIntervalSince1970: 0),
            reason: .initialPlan,
            vehicleProfileID: VehicleProfileID(),
            constraint: makeConstraint()
        )
        let data = try JSONEncoder().encode(original)
        var json = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(json["route"] == nil, "The memberwise init's nil defaults must not even encode these keys")
        json.removeValue(forKey: "route")
        json.removeValue(forKey: "optimizerResult")
        json.removeValue(forKey: "explanation")
        json.removeValue(forKey: "profile")
        let prunedData = try JSONSerialization.data(withJSONObject: json)

        let decoded = try JSONDecoder().decode(TripPlanRevision.self, from: prunedData)
        #expect(decoded.route == nil)
        #expect(decoded.optimizerResult == nil)
        #expect(decoded.explanation == nil)
        #expect(decoded.profile == nil)
    }

    @Test func encodeDecodeRoundtripPreservesAFrozenPlan() throws {
        let station = ChargingStation(
            id: ChargingSiteID(),
            coordinate: Coordinate(latitude: 52, longitude: 13),
            operatorIdentity: OrganizationIdentity(id: "op", displayName: "Op", role: .chargePointOperator),
            connectors: [ConnectorCapability(connectorType: .ccs, maxPower: .kilowatts(150))],
            accessRestriction: .publicAccess,
            observations: [ChargingDataObservation(
                source: ChargingDataObservation.SourceID(raw: "test"), upstreamStationID: "1",
                fetchedAt: Date(timeIntervalSince1970: 0), freshness: .fresh, detailURL: nil
            )],
            identity: ChargingSiteIdentity(confidence: .singleSource, mergedFrom: [ChargingDataObservation.SourceID(raw: "test")])
        )
        let price = EffectivePrice(
            amount: Money(minorUnits: 1_000, currency: CurrencyCode(raw: "EUR")),
            range: nil, source: .providerObservation, confidence: .singleSource,
            explanation: PlanExplanation.Fact(stage: .priceResolution, statement: "test")
        )
        let stopPlan = ChargingStopPlan(
            id: ChargingStopID(), station: station,
            arrivalSoC: StateOfCharge(percentage: 20), departureSoC: StateOfCharge(percentage: 80),
            estimatedDuration: .seconds(1_200), effectivePrice: price,
            reasonSelected: PlanExplanation.Fact(stage: .stopOptimization, statement: "selected"),
            alternatives: []
        )
        let polyline = Polyline(coordinates: [Coordinate(latitude: 52, longitude: 13), Coordinate(latitude: 53, longitude: 13)])
        let route = RouteCandidate(
            polyline: polyline,
            segments: [RouteSegment(polyline: polyline, distance: .kilometers(100), expectedSpeed: .kilometersPerHour(100))],
            expectedTravelTime: .seconds(3_600), trafficAware: true
        )
        let optimizerResult = StopOptimizer.Result(plan: [stopPlan], infeasible: false, facts: [stopPlan.reasonSelected])
        let explanation = PlanExplanation(facts: optimizerResult.facts)

        let original = try TripPlanRevision(
            id: TripPlanRevisionID(),
            planID: TripPlanID(),
            revisionNumber: 1,
            parentRevisionID: nil,
            createdAt: Date(timeIntervalSince1970: 0),
            reason: .initialPlan,
            vehicleProfileID: VehicleProfileID(),
            constraint: makeConstraint(),
            route: route,
            optimizerResult: optimizerResult,
            explanation: explanation,
            profile: .balanced
        )
        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(TripPlanRevision.self, from: data)

        #expect(decoded.route == route)
        #expect(decoded.optimizerResult == optimizerResult)
        #expect(decoded.explanation == explanation)
        #expect(decoded.profile == .balanced)
    }
}
