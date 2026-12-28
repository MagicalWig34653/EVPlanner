import Testing
@testable import EVDomain

@Suite("Plan explanation builder")
struct PlanExplanationBuilderTests {
    @Test func preservesEveryFactAndItsOrder() {
        let facts = [
            PlanExplanation.Fact(stage: .constraintFiltering, statement: "first", appliedRule: "rule-a"),
            PlanExplanation.Fact(stage: .stopOptimization, statement: "second"),
            PlanExplanation.Fact(stage: .constraintFiltering, statement: "first", appliedRule: "rule-a"),
        ]
        #expect(PlanExplanationBuilder.build(from: facts).facts == facts)
    }
}
