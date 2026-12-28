import EVCore
import Foundation
import Testing
@testable import EVDomain

@Suite("TripCostCalculator")
struct TripCostCalculatorTests {
    private let eur = CurrencyCode(raw: "EUR")
    private let chf = CurrencyCode(raw: "CHF")

    @Test func pointPricesSumExactly() {
        let result = TripCostCalculator.total(for: [stop(price: point(100)), stop(price: point(250))])
        #expect(result.total == money(350))
        #expect(result.range == nil)
        #expect(!result.currencyConflict)
    }

    @Test func conflictingCurrencyIsExcludedFlaggedAndRetainedPerStop() {
        let euro = stop(price: point(100))
        let swiss = stop(price: point(200, currency: chf))
        let result = TripCostCalculator.total(for: [euro, swiss])
        #expect(result.total == money(100))
        #expect(result.currencyConflict)
        #expect(result.perStop.count == 2)
        #expect(result.perStop[swiss.id] == swiss.effectivePrice)
        #expect(result.facts.contains { $0.statement.contains("CHF") && $0.statement.contains("excluded") })
    }

    @Test func rangeDowngradesWholeTripAndIncludesPriorPoints() {
        let result = TripCostCalculator.total(for: [stop(price: point(100)), stop(price: ranged(50, 150))])
        #expect(result.total == nil)
        #expect(result.range == money(150)...money(250))
    }

    @Test func unresolvedStopInvalidatesBothAggregatesButRetainsDetails() {
        let known = stop(price: point(100))
        let unknown = stop(price: unresolved())
        let result = TripCostCalculator.total(for: [known, unknown])
        #expect(result.total == nil)
        #expect(result.range == nil)
        #expect(result.perStop.count == 2)
        #expect(result.perStop[unknown.id] == unknown.effectivePrice)
        #expect(result.facts.contains { $0.statement.contains("entirely unresolved") })
    }

    @Test func emptyPlanDoesNotFabricateCurrency() {
        let result = TripCostCalculator.total(for: [])
        #expect(result.total == nil)
        #expect(result.range == nil)
        #expect(result.perStop.isEmpty)
        #expect(!result.currencyConflict)
        #expect(result.facts.first?.statement.contains("No stops were selected") == true)
    }

    private func money(_ units: Int, currency: CurrencyCode? = nil) -> Money { Money(minorUnits: units, currency: currency ?? eur) }
    private func point(_ units: Int, currency: CurrencyCode? = nil) -> EffectivePrice {
        EffectivePrice(amount: money(units, currency: currency), range: nil, source: .personalTariff, confidence: .verified, explanation: priceFact())
    }
    private func ranged(_ lower: Int, _ upper: Int) -> EffectivePrice {
        EffectivePrice(amount: nil, range: money(lower)...money(upper), source: .providerObservation, confidence: .uncertain, explanation: priceFact())
    }
    private func unresolved() -> EffectivePrice {
        EffectivePrice(amount: nil, range: nil, source: .providerObservation, confidence: .uncertain, explanation: priceFact())
    }
    private func priceFact() -> PlanExplanation.Fact { .init(stage: .priceResolution, statement: "fixture") }

    private func stop(price: EffectivePrice) -> ChargingStopPlan {
        let source = ChargingDataObservation.SourceID(raw: "fixture")
        let station = ChargingStation(
            id: .init(), coordinate: .init(latitude: 48, longitude: 8),
            operatorIdentity: .init(id: "operator", displayName: "Operator", role: .chargePointOperator),
            connectors: [.init(connectorType: .ccs, maxPower: .kilowatts(150))],
            observations: [.init(source: source, upstreamStationID: UUID().uuidString, fetchedAt: Date(timeIntervalSince1970: 0), freshness: .fresh, detailURL: nil)],
            identity: .init(confidence: .singleSource, mergedFrom: [source])
        )
        return ChargingStopPlan(
            id: .init(), station: station, arrivalSoC: .init(percentage: 20), departureSoC: .init(percentage: 80),
            estimatedDuration: .seconds(1_200), effectivePrice: price,
            reasonSelected: .init(stage: .stopOptimization, statement: "fixture"), alternatives: []
        )
    }
}
