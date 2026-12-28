import EVCore

protocol LocationSource: Sendable {
    func currentCoordinate() async throws -> Coordinate
}
