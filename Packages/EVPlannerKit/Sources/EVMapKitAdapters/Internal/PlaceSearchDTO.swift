struct PlaceSearchResponseDTO: Sendable, Codable, Hashable {
    var items: [PlaceItemDTO]
}

struct PlaceItemDTO: Sendable, Codable, Hashable {
    var name: String?
    var subtitle: String?
    var latitude: Double
    var longitude: Double
}
