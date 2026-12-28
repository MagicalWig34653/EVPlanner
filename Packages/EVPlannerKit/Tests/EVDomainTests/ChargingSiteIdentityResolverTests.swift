import EVCore
import Foundation
import Testing
@testable import EVDomain

@Suite("ChargingSiteIdentityResolver")
struct ChargingSiteIdentityResolverTests {
    private let goingElectric = ChargingDataObservation.SourceID(raw: "goingelectric")
    private let openChargeMap = ChargingDataObservation.SourceID(raw: "openchargemap")

    @Test func sharedSourceAndUpstreamIDCollapseBeforeGeometry() {
        let firstObservation = observation(source: goingElectric, upstreamID: "same", fetchedAt: 1)
        let secondObservation = observation(source: goingElectric, upstreamID: "same", fetchedAt: 2)
        let first = station(longitude: 11, observations: [firstObservation])
        let second = station(longitude: 12, observations: [secondObservation])

        let resolved = ChargingSiteIdentityResolver.resolve([first, second])

        #expect(resolved.count == 1)
        #expect(Set(resolved[0].observations) == [firstObservation, secondObservation])
        #expect(resolved[0].coordinate == first.coordinate)
        #expect(resolved[0].identity.confidence == .singleSource)
    }

    @Test func matchingOperatorMergesConnectorsAndKeepsHigherPower() {
        let first = station(
            longitude: 11,
            source: goingElectric,
            upstreamID: "one",
            connectors: [capability(.ccs, 50), capability(.type2, 22)]
        )
        let second = station(
            longitude: 11.0002,
            source: openChargeMap,
            upstreamID: "two",
            connectors: [capability(.ccs, 150), capability(.chademo, 100)]
        )

        let resolved = ChargingSiteIdentityResolver.resolve([first, second])

        #expect(resolved.count == 1)
        #expect(resolved[0].identity.confidence == .verified)
        #expect(resolved[0].connectors.count == 3)
        #expect(resolved[0].connectors.first { $0.connectorType == .ccs }?.maxPower == .kilowatts(150))
    }

    @Test func differentSourcesWithMatchingOperatorClaimVerifiedConfidence() {
        let first = station(longitude: 11, source: goingElectric, upstreamID: "one")
        let second = station(longitude: 11.0002, source: openChargeMap, upstreamID: "two")

        let resolved = ChargingSiteIdentityResolver.resolve([first, second])

        #expect(resolved.count == 1)
        #expect(resolved[0].identity.confidence == .verified)
        #expect(Set(resolved[0].observations.map(\.source)) == [goingElectric, openChargeMap])
    }

    @Test func sameSourceNearDuplicatesMergeButNeverClaimVerifiedConfidence() {
        let first = station(longitude: 11, source: goingElectric, upstreamID: "one")
        let second = station(longitude: 11.0002, source: goingElectric, upstreamID: "two")

        let resolved = ChargingSiteIdentityResolver.resolve([first, second])

        #expect(resolved.count == 1)
        #expect(
            resolved[0].identity.confidence == .singleSource,
            "Near-duplicates from one provider are not independent verification"
        )
    }

    @Test func conflictingProximateStationsBothBecomeUncertainNeitherMergedNorDropped() {
        let first = station(
            longitude: 11,
            operatorID: "operator-a",
            source: goingElectric,
            upstreamID: "one",
            connectors: [capability(.ccs, 150)],
            confidence: .verified
        )
        let second = station(
            longitude: 11.0002,
            operatorID: "operator-b",
            source: openChargeMap,
            upstreamID: "two",
            connectors: [capability(.chademo, 100)],
            confidence: .singleSource
        )

        let resolved = ChargingSiteIdentityResolver.resolve([first, second])

        #expect(resolved.count == 2, "Conflicting proximate stations must neither merge nor be dropped")
        #expect(Set(resolved.map(\.id)) == [first.id, second.id])
        #expect(resolved.allSatisfy { $0.identity.confidence == .uncertain })
    }

    @Test func proximityGroupingChainsTransitively() {
        let first = station(longitude: 11, source: goingElectric, upstreamID: "one")
        let middle = station(longitude: 11.0004, source: openChargeMap, upstreamID: "two")
        let last = station(
            longitude: 11.0008,
            source: ChargingDataObservation.SourceID(raw: "third"),
            upstreamID: "three"
        )

        #expect(first.coordinate.greatCircleDistance(to: middle.coordinate).meters < 50)
        #expect(middle.coordinate.greatCircleDistance(to: last.coordinate).meters < 50)
        #expect(first.coordinate.greatCircleDistance(to: last.coordinate).meters > 50)
        let resolved = ChargingSiteIdentityResolver.resolve([first, middle, last])
        #expect(resolved.count == 1)
        #expect(resolved[0].observations.count == 3)
    }

    /// Codex review, Slice 7: agreement must hold for the WHOLE proximity
    /// group, not for some pair within it. A and B agree (matching
    /// operator); C is proximate to B but genuinely conflicts (different
    /// operator, no connector overlap). The previous implementation merged
    /// all three anyway because *some* pair agreed — this must instead
    /// leave every member of the group separate and `.uncertain`, since the
    /// group as a whole cannot agree on a single identity.
    @Test func oneDisagreeingMemberPreventsTheWholeGroupFromMerging() {
        let agreeingA = station(
            longitude: 11,
            operatorID: "shared-operator",
            source: goingElectric,
            upstreamID: "a",
            connectors: [capability(.ccs, 150)]
        )
        let agreeingB = station(
            longitude: 11.0002,
            operatorID: "shared-operator",
            source: openChargeMap,
            upstreamID: "b",
            connectors: [capability(.type2, 22)]
        )
        let conflictingC = station(
            longitude: 11.0004,
            operatorID: "different-operator",
            source: ChargingDataObservation.SourceID(raw: "third"),
            upstreamID: "c",
            connectors: [capability(.chademo, 100)]
        )

        #expect(agreeingA.coordinate.greatCircleDistance(to: conflictingC.coordinate).meters < 50)

        let resolved = ChargingSiteIdentityResolver.resolve([agreeingA, agreeingB, conflictingC])

        #expect(resolved.count == 3, "A genuinely conflicting third member must block the whole group's merge")
        #expect(Set(resolved.map(\.id)) == [agreeingA.id, agreeingB.id, conflictingC.id])
        #expect(resolved.allSatisfy { $0.identity.confidence == .uncertain })
    }

    /// Codex review, Slice 7: collapsing same-source/same-upstream-ID
    /// duplicates must never let a stale `.verified` confidence survive
    /// once the actual merged evidence turns out to be single-source.
    @Test func sameSourceUpstreamIDCollapseNeverPreservesAStaleVerifiedConfidence() {
        let firstObservation = observation(source: goingElectric, upstreamID: "same", fetchedAt: 1)
        let secondObservation = observation(source: goingElectric, upstreamID: "same", fetchedAt: 2)
        let first = station(
            longitude: 11,
            observations: [firstObservation],
            confidence: .verified
        )
        let second = station(longitude: 12, observations: [secondObservation])

        let resolved = ChargingSiteIdentityResolver.resolve([first, second])

        #expect(resolved.count == 1)
        #expect(
            resolved[0].identity.confidence == .singleSource,
            "Both records share one source (goingelectric), so this must never claim .verified"
        )
    }

    private func station(
        longitude: Double,
        operatorID: String = "operator",
        source: ChargingDataObservation.SourceID? = nil,
        upstreamID: String = "station",
        observations: [ChargingDataObservation]? = nil,
        connectors: [ConnectorCapability] = [
            ConnectorCapability(connectorType: .ccs, maxPower: .kilowatts(150)),
        ],
        confidence: DataConfidence = .singleSource
    ) -> ChargingStation {
        let actualSource = source ?? goingElectric
        let actualObservations = observations ?? [observation(
            source: actualSource,
            upstreamID: upstreamID,
            fetchedAt: 1
        )]
        return ChargingStation(
            id: ChargingSiteID(rawValue: UUID()),
            coordinate: Coordinate(latitude: 48, longitude: longitude),
            operatorIdentity: OrganizationIdentity(
                id: operatorID,
                displayName: operatorID.capitalized,
                role: .chargePointOperator
            ),
            connectors: connectors,
            accessRestriction: .publicAccess,
            openingHours: OpeningHours(availability: .alwaysOpen),
            observations: actualObservations,
            identity: ChargingSiteIdentity(
                confidence: confidence,
                mergedFrom: Array(Set(actualObservations.map(\.source)))
            )
        )
    }

    private func observation(
        source: ChargingDataObservation.SourceID,
        upstreamID: String,
        fetchedAt: TimeInterval
    ) -> ChargingDataObservation {
        ChargingDataObservation(
            source: source,
            upstreamStationID: upstreamID,
            fetchedAt: Date(timeIntervalSince1970: fetchedAt),
            freshness: .fresh,
            detailURL: nil
        )
    }

    private func capability(_ type: ConnectorType, _ kilowatts: Double) -> ConnectorCapability {
        ConnectorCapability(connectorType: type, maxPower: .kilowatts(kilowatts))
    }
}
