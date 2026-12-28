import EVCore
import Foundation
import Testing
@testable import EVDomain

@Suite("TripPlan status transitions")
struct TripPlanTests {
    private func makePlan(status: TripPlan.Status) -> TripPlan {
        TripPlan(
            id: TripPlanID(),
            status: status,
            isFavorite: false,
            headRevisionID: nil,
            vehicleProfileID: VehicleProfileID(),
            createdAt: Date(timeIntervalSince1970: 0),
            updatedAt: Date(timeIntervalSince1970: 0)
        )
    }

    // MARK: Every allowed transition asserts the resulting status.

    @Test(arguments: [
        (TripPlan.Status.draft, TripPlan.Status.planned),
        (.draft, .archived),
        (.planned, .active),
        (.planned, .archived),
        (.active, .completed),
        (.completed, .archived),
    ])
    func allowedTransitionSucceeds(from: TripPlan.Status, to: TripPlan.Status) throws {
        let plan = makePlan(status: from)
        let result = try plan.transitioning(to: to)
        #expect(result.status == to)
        // Every other field is preserved — a transition is a status change,
        // not a general-purpose mutation.
        #expect(result.id == plan.id)
        #expect(result.isFavorite == plan.isFavorite)
        #expect(result.headRevisionID == plan.headRevisionID)
    }

    // MARK: Every forbidden transition throws — never a silent no-op.

    /// Independently mirrors `03-DOMAIN-MODEL.md`'s `TripPlan.status`
    /// diagram as a literal set, rather than reading `TripPlan
    /// .allowedTransitions` — a Codex review found the original version of
    /// this test compared production output against that same production
    /// table, so a wrong entry added to the table would pass undetected for
    /// every edge except the six explicitly named above.
    private static let independentlyExpectedAllowedPairs: Set<[TripPlan.Status]> = [
        [.draft, .planned],
        [.draft, .archived],
        [.planned, .active],
        [.planned, .archived],
        [.active, .completed],
        [.completed, .archived],
    ]

    @Test func everyPairNotIndependentlyExpectedThrows() {
        for from in TripPlan.Status.allCases {
            for to in TripPlan.Status.allCases {
                let plan = makePlan(status: from)
                let isAllowed = Self.independentlyExpectedAllowedPairs.contains([from, to])
                do {
                    let result = try plan.transitioning(to: to)
                    #expect(isAllowed, "unexpectedly allowed \(from) -> \(to), got \(result.status)")
                } catch {
                    #expect(!isAllowed, "unexpectedly forbidden \(from) -> \(to)")
                    #expect(error == .forbidden(from: from, to: to))
                }
            }
        }
    }

    private func expectForbidden(_ plan: TripPlan, to target: TripPlan.Status) {
        do {
            _ = try plan.transitioning(to: target)
            Issue.record("expected \(plan.status) -> \(target) to throw")
        } catch {
            #expect(error == .forbidden(from: plan.status, to: target))
        }
    }

    @Test func archivedIsTerminal() {
        let plan = makePlan(status: .archived)
        for target in TripPlan.Status.allCases {
            expectForbidden(plan, to: target)
        }
    }

    @Test func draftCannotSkipDirectlyToActiveOrCompleted() {
        let plan = makePlan(status: .draft)
        expectForbidden(plan, to: .active)
        expectForbidden(plan, to: .completed)
    }

    @Test func activeCannotSkipDirectlyToArchived() {
        expectForbidden(makePlan(status: .active), to: .archived)
    }

    // MARK: isFavorite is orthogonal — ADR-0018.

    @Test func isFavoriteIsIndependentOfStatusTransitions() throws {
        var plan = makePlan(status: .planned)
        plan.isFavorite = true
        let active = try plan.transitioning(to: .active)
        #expect(active.isFavorite)
        let completed = try active.transitioning(to: .completed)
        #expect(completed.isFavorite)
    }
}
