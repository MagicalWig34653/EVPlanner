public struct ChargingSiteIdentity: Sendable, Codable, Hashable {
    public let confidence: DataConfidence
    public let mergedFrom: [ChargingDataObservation.SourceID]

    public init(
        confidence: DataConfidence,
        mergedFrom: [ChargingDataObservation.SourceID]
    ) {
        self.confidence = confidence
        self.mergedFrom = mergedFrom
    }
}
