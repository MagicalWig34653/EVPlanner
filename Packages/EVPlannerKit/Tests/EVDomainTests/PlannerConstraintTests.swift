import EVCore
import Foundation
import Testing
@testable import EVDomain

@Suite("PlannerConstraint")
struct PlannerConstraintTests {
    @Test func defaultsMinimumStationPowerToNilAndExclusionsToEmpty() {
        let constraint = PlannerConstraint(reserve: StateOfCharge(percentage: 10))
        #expect(constraint.minimumStationPower == nil)
        #expect(constraint.exclusions.isEmpty)
    }

    /// Codex review, Slice 7: `TripPlanRevisionPayloadV1` persists
    /// `PlannerConstraint` directly (`EVPersistence/Payloads/
    /// TripPlanRevisionPayload.swift`). Data encoded before this slice has
    /// neither `minimumStationPower` nor `exclusions` in its JSON at all —
    /// this proves that decoding such a payload still succeeds, with the
    /// same defaults the memberwise `init` uses, rather than throwing.
    @Test func decodesPreSliceSevenPayloadMissingBothNewKeysEntirely() throws {
        let legacyJSON = Data("""
        {"reserve": {"percentage": 15}}
        """.utf8)

        let decoded = try JSONDecoder().decode(PlannerConstraint.self, from: legacyJSON)

        #expect(decoded.reserve == StateOfCharge(percentage: 15))
        #expect(decoded.minimumStationPower == nil)
        #expect(decoded.exclusions.isEmpty)
    }

    @Test func roundTripsThroughEncodeAndDecodeWithBothNewFieldsPopulated() throws {
        let constraint = PlannerConstraint(
            reserve: StateOfCharge(percentage: 20),
            minimumStationPower: .kilowatts(50),
            exclusions: [
                ExclusionRule(
                    organization: OrganizationIdentity(id: "op", displayName: "Op", role: .chargePointOperator),
                    scope: .global,
                    reason: "test"
                ),
            ]
        )

        let data = try JSONEncoder().encode(constraint)
        let decoded = try JSONDecoder().decode(PlannerConstraint.self, from: data)

        #expect(decoded == constraint)
    }
}
