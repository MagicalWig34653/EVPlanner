import EVCore
import Foundation
import Testing
@testable import EVDomain

@Suite("EffectivePriceResolver")
struct EffectivePriceResolverTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let eur = CurrencyCode(raw: "EUR")
    private let chf = CurrencyCode(raw: "CHF")

    @Test func expiredTariffIsIgnored() {
        let expired = tariff(name: "Expired", energy: 10, session: 20, validity: DateInterval(start: now.addingTimeInterval(-200), end: now.addingTimeInterval(-100)))
        let observation = observation(energy: 30, session: 40)
        let result = EffectivePriceResolver.resolve(candidateCountry: nil, candidateOrganizations: [organization("Expired")], observations: [observation], tariffs: [expired], asOf: now)
        #expect(result.amount == money(70))
        #expect(result.source == .providerObservation)
    }

    @Test func lowerPriorityNumberWinsAndEqualPriorityKeepsInputOrder() {
        let first = tariff(name: "First", energy: 1, session: 2, priority: 2)
        let winner = tariff(name: "Winner", energy: 30, session: 40, priority: 1)
        let tiedLater = tariff(name: "Later", energy: 90, session: 90, priority: 1)
        let result = EffectivePriceResolver.resolve(
            candidateCountry: nil,
            candidateOrganizations: [organization("First"), organization("Winner"), organization("Later")],
            observations: [], tariffs: [first, winner, tiedLater], asOf: now
        )
        #expect(result.amount == money(70))
        #expect(result.explanation.statement.contains("Winner"))
    }

    @Test func tariffForADifferentOrganizationNeverPricesThisCandidate() {
        let otherOperatorsTariff = tariff(name: "Someone Else", energy: 5, session: 5, priority: 0)
        let observation = observation(energy: 30, session: 40)
        let result = EffectivePriceResolver.resolve(
            candidateCountry: nil, candidateOrganizations: [organization("This Station's Operator")],
            observations: [observation], tariffs: [otherOperatorsTariff], asOf: now
        )
        #expect(result.amount == money(70), "The unrelated tariff must not win just because it has the lowest priority number")
        #expect(result.source == .providerObservation)
    }

    @Test func currencyMismatchDoesNotFillMissingSessionFee() {
        let partial = tariff(name: "Euro tariff", energy: 50, session: nil)
        let swiss = observation(currency: chf, energy: nil, session: 20)
        let result = EffectivePriceResolver.resolve(candidateCountry: nil, candidateOrganizations: [organization("Euro tariff")], observations: [swiss], tariffs: [partial], asOf: now)
        #expect(result.amount == nil)
        #expect(result.range == money(50)...money(50))
        #expect(result.confidence == .uncertain)
        #expect(result.explanation.statement.contains("Currency mismatch prevented filling: session fee"))
    }

    @Test func incompleteInputRangeUsesOnlyRealEvidenceForUpperBound() {
        let winner = tariff(name: "Partial", energy: 50, session: nil, priority: 0)
        let evidence = tariff(name: "Evidence", energy: nil, session: 80, priority: 10)
        let result = EffectivePriceResolver.resolve(
            candidateCountry: nil, candidateOrganizations: [organization("Partial"), organization("Evidence")],
            observations: [], tariffs: [winner, evidence], asOf: now
        )
        #expect(result.amount == nil)
        #expect(result.range == money(50)...money(130))
    }

    @Test func evidenceFromAnUnrelatedOrganizationIsNeverUsedForTheUpperBound() {
        let winner = tariff(name: "Partial", energy: 50, session: nil, priority: 0)
        let unrelated = tariff(name: "Unrelated", energy: nil, session: 999, priority: 10)
        let result = EffectivePriceResolver.resolve(
            candidateCountry: nil, candidateOrganizations: [organization("Partial")],
            observations: [], tariffs: [winner, unrelated], asOf: now
        )
        #expect(result.amount == nil)
        #expect(result.range == money(50)...money(50), "An unrelated organization's tariff must never bound this candidate's range")
    }

    /// Second Codex review round, Slice 9: the first `validFrom` fix only
    /// stopped a future-dated observation from winning outright as the
    /// primary observation — it could still silently inflate a range's
    /// upper bound via the "scan every other observation for real evidence"
    /// path, since that scan used the unfiltered `observations` array.
    @Test func futureDatedObservationNeverInflatesTheRangeUpperBound() {
        let winner = tariff(name: "Partial", energy: 50, session: nil, priority: 0)
        let notYetValid = observation(energy: nil, session: 999, validFrom: now.addingTimeInterval(100))
        let result = EffectivePriceResolver.resolve(
            candidateCountry: nil, candidateOrganizations: [organization("Partial")],
            observations: [notYetValid], tariffs: [winner], asOf: now
        )
        #expect(result.amount == nil)
        #expect(result.range == money(50)...money(50), "A not-yet-valid observation must never bound this candidate's range")
    }

    @Test func noEvidenceForMissingComponentProducesDegenerateHonestRange() {
        let result = EffectivePriceResolver.resolve(candidateCountry: nil, candidateOrganizations: [organization("Partial")], observations: [], tariffs: [tariff(name: "Partial", energy: 50, session: nil)], asOf: now)
        #expect(result.amount == nil)
        #expect(result.range == money(50)...money(50))
    }

    private func organization(_ name: String) -> OrganizationIdentity {
        OrganizationIdentity(id: name, displayName: name, role: .mobilityProvider)
    }

    private func money(_ units: Int, currency: CurrencyCode? = nil) -> Money {
        Money(minorUnits: units, currency: currency ?? eur)
    }

    private func tariff(name: String, energy: Int?, session: Int?, validity: DateInterval? = nil, priority: Int = 0) -> PersonalTariff {
        PersonalTariff(
            id: PersonalTariffID(), organization: OrganizationIdentity(id: name, displayName: name, role: .mobilityProvider), countryScope: nil,
            components: TariffComponents(energyRate: energy.map { money($0) }, sessionFee: session.map { money($0) }, blockingFee: nil),
            validity: validity, priority: priority
        )
    }

    private func observation(currency: CurrencyCode? = nil, energy: Int?, session: Int?, validFrom: Date? = nil) -> PriceObservation {
        let currency = currency ?? eur
        return PriceObservation(
            source: .init(raw: "fixture"), currency: currency,
            energyRate: energy.map { money($0, currency: currency) }, sessionFee: session.map { money($0, currency: currency) }, blockingFee: nil,
            taxStatus: .grossPrice, validFrom: validFrom ?? now, fetchedAt: now
        )
    }
}
