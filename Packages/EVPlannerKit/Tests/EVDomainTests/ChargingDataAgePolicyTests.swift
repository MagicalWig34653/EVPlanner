import EVCore
import EVDomain
import Foundation
import Testing

@Suite("Charging data age policy")
struct ChargingDataAgePolicyTests {
    @Test func disclosureThresholdIsStrictlyGreaterThanOneHour() {
        let fetchedAt = Date(timeIntervalSince1970: 1_700_000_000.25)

        #expect(ChargingDataAgePolicy.disclosure(
            forFetchedAt: fetchedAt,
            asOf: fetchedAt.addingTimeInterval(3_599)
        ) == .recent)
        #expect(ChargingDataAgePolicy.disclosure(
            forFetchedAt: fetchedAt,
            asOf: fetchedAt.addingTimeInterval(3_600)
        ) == .recent)

        let disclosure = ChargingDataAgePolicy.disclosure(
            forFetchedAt: fetchedAt,
            asOf: fetchedAt.addingTimeInterval(3_601)
        )
        #expect(disclosure == .discloseFetchTime(fetchedAt))
        guard case let .discloseFetchTime(returnedFetchedAt) = disclosure else {
            Issue.record("Expected the fetch time to be disclosed")
            return
        }
        #expect(returnedFetchedAt == fetchedAt)
    }

    @Test func cacheTTLIsExactlyTwentyFourHours() {
        #expect(ChargingDataAgePolicy.cacheTTL.seconds == 86_400)
    }
}
