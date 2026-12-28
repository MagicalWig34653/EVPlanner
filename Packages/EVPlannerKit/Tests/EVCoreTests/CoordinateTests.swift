import Foundation
import Testing
@testable import EVCore

@Suite("Coordinate")
struct CoordinateTests {
    @Test func validityIncludesCanonicalBoundsAndRejectsInvalidValues() {
        #expect(Coordinate(latitude: 0, longitude: 0).isValid)
        #expect(Coordinate(latitude: 90, longitude: 180).isValid)
        #expect(Coordinate(latitude: -90, longitude: -180).isValid)
        #expect(!Coordinate(latitude: 91, longitude: 0).isValid)
        #expect(!Coordinate(latitude: 0, longitude: 181).isValid)
        #expect(!Coordinate(latitude: .nan, longitude: 0).isValid)
        #expect(!Coordinate(latitude: 0, longitude: .infinity).isValid)
    }

    @Test func codableRoundTripPreservesComponentsExactly() throws {
        let coordinate = Coordinate(latitude: 48.1351, longitude: 11.5820)
        let decoded = try JSONDecoder().decode(Coordinate.self, from: JSONEncoder().encode(coordinate))

        #expect(decoded.latitude == coordinate.latitude)
        #expect(decoded.longitude == coordinate.longitude)
    }
}
