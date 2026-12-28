import EVCore
import Foundation
import Testing
@testable import EVDomain

@Suite("Pricing domain values")
struct EffectivePriceTests {
    @Test func effectivePriceCodableRoundTripPreservesRangeAndProvenance() throws {
        let eur = CurrencyCode(raw: "EUR")
        let price = EffectivePrice(
            amount: nil,
            range: Money(minorUnits: 1_000, currency: eur)...Money(minorUnits: 1_500, currency: eur),
            source: .providerObservation,
            confidence: .uncertain,
            explanation: .init(
                stage: .priceResolution,
                statement: "Session fee is uncertain",
                appliedRule: "PriceObservation(provider)"
            )
        )

        let decoded = try JSONDecoder().decode(
            EffectivePrice.self,
            from: JSONEncoder().encode(price)
        )
        #expect(decoded == price)
    }

    @Test func priceObservationCodableRoundTripPreservesComponents() throws {
        let eur = CurrencyCode(raw: "EUR")
        let observation = PriceObservation(
            source: .init(raw: "provider"),
            currency: eur,
            energyRate: .init(minorUnits: 49, currency: eur),
            sessionFee: .init(minorUnits: 99, currency: eur),
            blockingFee: .init(
                gracePeriod: .seconds(600),
                perMinuteFee: .init(minorUnits: 10, currency: eur),
                maximumFee: .init(minorUnits: 1_500, currency: eur)
            ),
            taxStatus: .grossPrice,
            validFrom: Date(timeIntervalSince1970: 1_700_000_000),
            fetchedAt: Date(timeIntervalSince1970: 1_700_000_100)
        )

        let decoded = try JSONDecoder().decode(
            PriceObservation.self,
            from: JSONEncoder().encode(observation)
        )
        #expect(decoded == observation)
    }
}
