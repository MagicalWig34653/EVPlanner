public struct PlanExplanation: Sendable, Codable, Hashable {
    public struct Fact: Sendable, Codable, Hashable {
        public let stage: PipelineStage
        public let statement: String
        public let appliedRule: String?

        public init(stage: PipelineStage, statement: String, appliedRule: String? = nil) {
            self.stage = stage
            self.statement = statement
            self.appliedRule = appliedRule
        }
    }

    public let facts: [Fact]

    public init(facts: [Fact]) {
        self.facts = facts
    }
}

public enum PipelineStage: Int, Sendable, Codable, Hashable, CaseIterable {
    case directions = 1
    case segmentation = 2
    case energySimulation = 3
    case reachabilityEnvelope = 4
    case corridorQuery = 5
    case identityReconciliation = 6
    case constraintFiltering = 7
    case chargingDuration = 8
    case priceResolution = 9
    case amenityRanking = 10
    case stopOptimization = 11
    case explanation = 12
}
