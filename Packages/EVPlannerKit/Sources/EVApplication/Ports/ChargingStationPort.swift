import EVCore
import EVDomain

public protocol ChargingStationPort: Sendable {
    func stations(
        inCorridor corridor: RouteCorridor,
        connectors: [ConnectorType]
    ) async throws -> [ChargingStation]
    func stations(
        nearby coordinate: Coordinate,
        radius: Distance,
        connectors: [ConnectorType]
    ) async throws -> [ChargingStation]
    func station(id upstreamID: String) async throws -> ChargingStation?
}
