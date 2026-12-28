import EVCore

public struct ConnectorCapability: Sendable, Codable, Hashable {
    public let connectorType: ConnectorType
    public let maxPower: Power

    public init(connectorType: ConnectorType, maxPower: Power) {
        self.connectorType = connectorType
        self.maxPower = maxPower
    }
}
