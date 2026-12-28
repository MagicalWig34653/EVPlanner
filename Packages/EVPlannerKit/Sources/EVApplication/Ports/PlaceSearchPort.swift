import EVCore
import EVDomain

public protocol PlaceSearchPort: Sendable {
    func search(query: String, near: Coordinate?, limit: Int) async throws -> [PlaceSuggestion]
}
