import EVCore

public struct Waypoint: Sendable, Codable, Hashable, Identifiable {
    public let id: WaypointID
    public var coordinate: Coordinate
    public var name: String?

    public init(
        id: WaypointID = WaypointID(),
        coordinate: Coordinate,
        name: String? = nil
    ) {
        self.id = id
        self.coordinate = coordinate
        self.name = name
    }
}
