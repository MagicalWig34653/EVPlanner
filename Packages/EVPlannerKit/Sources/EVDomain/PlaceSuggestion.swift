import Foundation
import EVCore

public struct PlaceSuggestion: Sendable, Codable, Hashable, Identifiable {
    public let id: UUID
    public let name: String
    public let subtitle: String?
    public let coordinate: Coordinate

    public init(
        id: UUID = UUID(),
        name: String,
        subtitle: String? = nil,
        coordinate: Coordinate
    ) {
        self.id = id
        self.name = name
        self.subtitle = subtitle
        self.coordinate = coordinate
    }
}
