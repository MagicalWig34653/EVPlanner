import EVCore
@testable import EVMapKitAdapters

// Compiled counterpart of Fixtures/DirectionsFixtures.swift. SwiftPM excludes
// files under the target's copied Fixtures resource directory from Swift sources.
enum DirectionsFixtures {
    static let path = [
        Coordinate(latitude: 52.5000, longitude: 13.4000),
        Coordinate(latitude: 52.5100, longitude: 13.4000),
        Coordinate(latitude: 52.5100, longitude: 13.4100),
        Coordinate(latitude: 52.5200, longitude: 13.4100),
    ]

    static func singleRoute(
        distanceMeters: Double = 3_000,
        travelTimeSeconds: Double = 300
    ) -> DirectionsResponseDTO {
        DirectionsResponseDTO(routes: [
            RouteDTO(
                name: "Primary",
                distanceMeters: distanceMeters,
                expectedTravelTimeSeconds: travelTimeSeconds,
                hasHighways: false,
                hasTolls: false,
                advisoryNotices: [],
                coordinates: path,
                steps: [
                    StepDTO(instructions: "Continue north", notice: nil, distanceMeters: 1_000, coordinates: Array(path[0...1])),
                    StepDTO(instructions: "Turn right", notice: nil, distanceMeters: 1_000, coordinates: Array(path[1...2])),
                    StepDTO(instructions: "Continue north", notice: nil, distanceMeters: 1_000, coordinates: Array(path[2...3])),
                ]
            ),
        ])
    }

    static let twoAlternatives = DirectionsResponseDTO(routes: [
        singleRoute().routes[0],
        RouteDTO(
            name: "Alternative",
            distanceMeters: 3_400,
            expectedTravelTimeSeconds: 360,
            hasHighways: true,
            hasTolls: false,
            advisoryNotices: ["Heavy traffic"],
            coordinates: [path[0], Coordinate(latitude: 52.505, longitude: 13.415), path[3]],
            steps: [
                StepDTO(
                    instructions: "Follow the alternative",
                    notice: "Heavy traffic",
                    distanceMeters: 3_400,
                    coordinates: [path[0], Coordinate(latitude: 52.505, longitude: 13.415), path[3]]
                ),
            ]
        ),
    ])

    static let empty = DirectionsResponseDTO(routes: [])

    static let invalidPolyline = DirectionsResponseDTO(routes: [
        RouteDTO(
            name: "Invalid polyline",
            distanceMeters: 100,
            expectedTravelTimeSeconds: 10,
            hasHighways: false,
            hasTolls: false,
            advisoryNotices: [],
            coordinates: [path[0]],
            steps: []
        ),
    ])

    static let invalidDistance = singleRoute(distanceMeters: 0)
}
