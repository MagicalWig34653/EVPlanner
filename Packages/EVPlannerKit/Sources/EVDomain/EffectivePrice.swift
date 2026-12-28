import EVCore

public struct EffectivePrice: Sendable, Codable, Hashable {
    /// A point amount and uncertainty range are mutually exclusive. Both are
    /// `nil` only when no price can be resolved.
    public let amount: Money?
    public let range: ClosedRange<Money>?
    public let source: EffectivePriceSource
    public let confidence: DataConfidence
    public let explanation: PlanExplanation.Fact

    public init(
        amount: Money?,
        range: ClosedRange<Money>?,
        source: EffectivePriceSource,
        confidence: DataConfidence,
        explanation: PlanExplanation.Fact
    ) {
        self.amount = amount
        self.range = range
        self.source = source
        self.confidence = confidence
        self.explanation = explanation
    }
}
