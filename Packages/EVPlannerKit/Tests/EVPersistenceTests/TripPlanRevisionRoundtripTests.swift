import EVCore
import EVDomain
import Foundation
import Testing
@testable import EVPersistence

// See CloudKitSchemaLintTests.swift's `.serialized` comment for why every
// suite in this target uses it.
@Suite("TripPlanRevision persistence roundtrip", .serialized)
struct TripPlanRevisionRoundtripTests {
    @Test func appendThenFetchReturnsEqualValue() async throws {
        let store = PersistenceStore(modelContainer: try PersistenceContainerFactory.makeContainer(inMemory: true))
        let planID = TripPlanID()
        let revision = try PersistenceFixtures.tripPlanRevision(planID: planID)

        try await store.appendRevision(revision)
        let fetched = try await store.fetchRevision(id: revision.id)

        #expect(fetched == revision)
    }

    @Test func appendingTwoRevisionsKeepsBothNeverOverwriting() async throws {
        // ADR-0006: revisions are immutable and append-only — appending a
        // second revision for the same plan must never replace the first.
        let store = PersistenceStore(modelContainer: try PersistenceContainerFactory.makeContainer(inMemory: true))
        let planID = TripPlanID()
        let first = try PersistenceFixtures.tripPlanRevision(planID: planID, revisionNumber: 1)
        let second = try PersistenceFixtures.tripPlanRevision(
            planID: planID,
            revisionNumber: 2,
            parentRevisionID: first.id
        )

        try await store.appendRevision(first)
        try await store.appendRevision(second)

        let revisions = try await store.fetchRevisions(forPlan: planID)
        #expect(revisions.count == 2)
        #expect(revisions.map(\.revisionNumber) == [1, 2])
        #expect(try await store.fetchRevision(id: first.id) == first)
        #expect(try await store.fetchRevision(id: second.id) == second)
    }

    // Regression test for a Codex finding: appendRevision inserted
    // unconditionally, so a duplicate id could silently coexist as a second
    // record rather than being rejected (ADR-0006's append-only guarantee).
    @Test func appendingADuplicateRevisionIDThrowsRatherThanCoexisting() async throws {
        let store = PersistenceStore(modelContainer: try PersistenceContainerFactory.makeContainer(inMemory: true))
        let planID = TripPlanID()
        let revisionID = TripPlanRevisionID()
        let first = try PersistenceFixtures.tripPlanRevision(id: revisionID, planID: planID, revisionNumber: 1)
        let duplicate = try PersistenceFixtures.tripPlanRevision(id: revisionID, planID: planID, revisionNumber: 1)
        try await store.appendRevision(first)

        do {
            try await store.appendRevision(duplicate)
            Issue.record("Expected appendRevision to throw for a duplicate id")
        } catch is PersistenceError {
            // expected
        }

        let revisions = try await store.fetchRevisions(forPlan: planID)
        #expect(revisions.count == 1)
    }

    @Test func fetchRevisionsOnlyReturnsRevisionsForTheRequestedPlan() async throws {
        let store = PersistenceStore(modelContainer: try PersistenceContainerFactory.makeContainer(inMemory: true))
        let planA = TripPlanID()
        let planB = TripPlanID()
        try await store.appendRevision(try PersistenceFixtures.tripPlanRevision(planID: planA))
        try await store.appendRevision(try PersistenceFixtures.tripPlanRevision(planID: planB))

        let revisionsForA = try await store.fetchRevisions(forPlan: planA)

        #expect(revisionsForA.count == 1)
        #expect(revisionsForA.first?.planID == planA)
    }

    @Test func unknownSchemaVersionFailsLoudlyRatherThanMisreading() throws {
        let payload = try TripPlanRevisionPayload.encode(
            TripPlanRevisionPayloadV1(vehicleProfileID: VehicleProfileID(), constraint: PlannerConstraint(reserve: StateOfCharge(percentage: 10)))
        )

        #expect(throws: PersistenceError.unknownSchemaVersion(99)) {
            try TripPlanRevisionPayload.decode(schemaVersion: 99, data: payload)
        }
    }

    @Test func schemaVersion1DecodesCorrectly() throws {
        // ADR-0007's own stated forward-compatibility test requirement: a
        // fixture-based test can load a schemaVersion: 1 payload and assert
        // it decodes correctly, independent of what "current" becomes later.
        let vehicleProfileID = VehicleProfileID()
        let constraint = PlannerConstraint(reserve: StateOfCharge(percentage: 20))
        let payload = try TripPlanRevisionPayload.encode(
            TripPlanRevisionPayloadV1(vehicleProfileID: vehicleProfileID, constraint: constraint)
        )

        let decoded = try TripPlanRevisionPayload.decode(schemaVersion: 1, data: payload)

        #expect(decoded.vehicleProfileID == vehicleProfileID)
        #expect(decoded.constraint == constraint)
        #expect(decoded.route == nil)
        #expect(decoded.optimizerResult == nil)
        #expect(decoded.explanation == nil)
        #expect(decoded.profile == nil)
    }

    @Test func schemaVersion2RoundTripsFrozenPlanFields() throws {
        let route = RouteCandidate(
            polyline: Polyline(coordinates: [Coordinate(latitude: 48, longitude: 11)]),
            segments: [],
            expectedTravelTime: .seconds(600),
            trafficAware: true
        )
        let optimizerResult = StopOptimizer.Result(
            plan: [],
            infeasible: false,
            facts: [PlanExplanation.Fact(stage: .stopOptimization, statement: "Selected", appliedRule: "fixture")]
        )
        let explanation = PlanExplanation(facts: optimizerResult.facts)
        let profile = OptimizationProfile.balanced
        let original = TripPlanRevisionPayloadV2(
            vehicleProfileID: VehicleProfileID(),
            constraint: PlannerConstraint(reserve: StateOfCharge(percentage: 20)),
            route: route,
            optimizerResult: optimizerResult,
            explanation: explanation,
            profile: profile
        )

        let data = try TripPlanRevisionPayload.encode(original)
        let decoded = try TripPlanRevisionPayload.decode(schemaVersion: 2, data: data)

        #expect(decoded.vehicleProfileID == original.vehicleProfileID)
        #expect(decoded.constraint == original.constraint)
        #expect(decoded.route == route)
        #expect(decoded.optimizerResult == optimizerResult)
        #expect(decoded.explanation == explanation)
        #expect(decoded.profile == profile)
    }
}
