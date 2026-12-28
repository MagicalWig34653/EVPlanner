public enum PlanExplanationBuilder {
    /// Stage 12 only aggregates facts produced by earlier stages; it performs
    /// no new planning computation.
    public static func build(from facts: [PlanExplanation.Fact]) -> PlanExplanation {
        PlanExplanation(facts: facts)
    }
}
