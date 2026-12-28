import EVCore

public struct EnergyEstimate: Sendable, Codable, Hashable {
    public let consumed: Energy
    /// Negative-grade recovery, already capped at the vehicle's regen limit.
    public let recuperated: Energy
    /// e.g. "no elevation data" — states an assumption explicitly rather
    /// than silently assuming flat terrain without saying so
    /// (docs/Architecture/03-DOMAIN-MODEL.md).
    public let confidenceNote: String?

    public init(consumed: Energy, recuperated: Energy, confidenceNote: String? = nil) {
        self.consumed = consumed
        self.recuperated = recuperated
        self.confidenceNote = confidenceNote
    }
}
