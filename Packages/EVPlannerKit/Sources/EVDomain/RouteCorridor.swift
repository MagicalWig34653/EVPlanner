import EVCore

/// The ordered bounding-box query tiles covering a route corridor
/// (`docs/architecture/05-PLANNING-PIPELINE.md`, stage 5).
public struct RouteCorridor: Sendable, Codable, Hashable {
    public let tiles: [BoundingBox]

    public init(tiles: [BoundingBox]) {
        self.tiles = tiles
    }
}
