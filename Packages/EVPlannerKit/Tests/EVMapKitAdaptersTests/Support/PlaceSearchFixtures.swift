@testable import EVMapKitAdapters

enum PlaceSearchFixtures {
    static let multipleItems = PlaceSearchResponseDTO(items: [
        PlaceItemDTO(name: " Berlin Central Station ", subtitle: " Europaplatz 1 ", latitude: 52.525_084, longitude: 13.369_402),
        PlaceItemDTO(name: "Brandenburg Gate", subtitle: "  ", latitude: 52.516_275, longitude: 13.377_704),
        PlaceItemDTO(name: "Museum Island", subtitle: nil, latitude: 52.516_934, longitude: 13.401_899),
    ])

    static let empty = PlaceSearchResponseDTO(items: [])
}
