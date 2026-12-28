import Foundation
import Testing
@testable import EVDomain

@Suite("Optimization profiles")
struct OptimizationProfileTests {
    @Test func shippedProfilesHaveDistinctIDsAndVersionOne() {
        let profiles = [OptimizationProfile.fastest, .cheapest, .balanced, .fewestStops]
        #expect(Set(profiles.map(\.id)).count == 4)
        #expect(profiles.allSatisfy { $0.version == 1 })
    }

    @Test func codableRoundTrip() throws {
        let data = try JSONEncoder().encode(OptimizationProfile.fastest)
        #expect(try JSONDecoder().decode(OptimizationProfile.self, from: data) == .fastest)
    }
}
