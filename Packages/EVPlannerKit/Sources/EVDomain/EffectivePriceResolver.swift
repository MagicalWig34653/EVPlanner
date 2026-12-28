import EVCore
import Foundation

/// Resolves immutable tariff and provider evidence into a price suitable for
/// planning. It never converts currencies or invents a non-zero estimate.
public enum EffectivePriceResolver {
    /// - Parameter candidateOrganizations: The station's own operator plus
    ///   every mobility provider it's reachable through. A `PersonalTariff`
    ///   only ever prices a station whose organization it actually names
    ///   (Codex review, Slice 9 — tariffs were previously matched by
    ///   country/validity alone and could silently price an unrelated
    ///   provider's station).
    public static func resolve(
        candidateCountry: ISOCountryCode?,
        candidateOrganizations: [OrganizationIdentity],
        observations: [PriceObservation],
        tariffs: [PersonalTariff],
        asOf now: Date
    ) -> EffectivePrice {
        let candidateOrganizationIDs = Set(candidateOrganizations.map(\.id))
        // `min` keeps the first input element when priorities tie. The tie-break
        // is arbitrary, but stable and therefore reproducible in explanations.
        var tariff: PersonalTariff?
        for candidate in tariffs where
            candidateOrganizationIDs.contains(candidate.organization.id)
                && (candidate.countryScope == nil || candidate.countryScope == candidateCountry)
                && (candidate.validity?.contains(now) ?? true) {
            if tariff == nil || candidate.priority < tariff!.priority {
                tariff = candidate
            }
        }
        // `validFrom` in the future means the observation is not yet in
        // effect (Codex review, Slice 9 — a future-dated observation could
        // otherwise win purely by having the latest `fetchedAt`). Filtered
        // once and reused below for the range-evidence scan too — a second
        // review round found a not-yet-valid observation could still have
        // inflated a range's upper bound even after it stopped being able
        // to win outright as the primary observation.
        let validObservations = observations.filter { $0.validFrom <= now }
        let observation = validObservations.max { $0.fetchedAt < $1.fetchedAt }

        guard tariff != nil || observation != nil else {
            // With no tariff there is no truthful basis for `.personalTariff`.
            return EffectivePrice(
                amount: nil,
                range: nil,
                source: .providerObservation,
                confidence: .uncertain,
                explanation: fact("No price data available.", rule: "unresolved")
            )
        }

        let source: EffectivePriceSource = tariff == nil ? .providerObservation : .personalTariff
        let reference = tariff.flatMap(referenceCurrency) ?? observation?.currency
        guard let currency = reference else {
            return EffectivePrice(
                amount: nil,
                range: nil,
                source: source,
                confidence: .uncertain,
                explanation: fact("Price data contained no currency-bearing component.", rule: rule(tariff, observation))
            )
        }

        let primary = tariff?.components ?? TariffComponents(
            energyRate: observation?.energyRate,
            sessionFee: observation?.sessionFee,
            blockingFee: observation?.blockingFee
        )
        var energyRate = compatible(primary.energyRate, with: currency)
        var sessionFee = compatible(primary.sessionFee, with: currency)
        var blockingFee = compatible(primary.blockingFee, with: currency)
        var filled: [String] = []
        var mismatches: [String] = []

        if tariff != nil, let observation {
            fill(&energyRate, name: "energy rate", from: observation.energyRate, currency: currency, filled: &filled, mismatches: &mismatches)
            fill(&sessionFee, name: "session fee", from: observation.sessionFee, currency: currency, filled: &filled, mismatches: &mismatches)
            fill(&blockingFee, name: "blocking fee", from: observation.blockingFee, currency: currency, filled: &filled, mismatches: &mismatches)
        }

        let statement = explanationStatement(
            tariff: tariff,
            observation: observation,
            filled: filled,
            mismatches: mismatches,
            blockingFeeKnown: blockingFee != nil
        )

        if let energyRate, let sessionFee, let amount = try? energyRate.adding(sessionFee) {
            // A blocking fee is conditional and time-based, so it cannot be
            // truthfully folded into the fixed energy-plus-session amount.
            return EffectivePrice(
                amount: amount,
                range: nil,
                source: source,
                confidence: tariff != nil && filled.isEmpty ? .verified : .singleSource,
                explanation: fact(statement, rule: rule(tariff, observation))
            )
        }

        let zero = Money(minorUnits: 0, currency: currency)
        let lowerEnergy = energyRate ?? zero
        let lowerSession = sessionFee ?? zero
        guard let lower = try? lowerEnergy.adding(lowerSession) else {
            return EffectivePrice(amount: nil, range: nil, source: source, confidence: .uncertain,
                                  explanation: fact(statement + " Incompatible primary currencies prevented a bound.", rule: rule(tariff, observation)))
        }
        let organizationScopedTariffs = tariffs.filter { candidateOrganizationIDs.contains($0.organization.id) }
        let upperEnergy = energyRate ?? maximumEnergy(in: validObservations, tariffs: organizationScopedTariffs, currency: currency) ?? zero
        let upperSession = sessionFee ?? maximumSession(in: validObservations, tariffs: organizationScopedTariffs, currency: currency) ?? zero
        guard let upper = try? upperEnergy.adding(upperSession) else {
            return EffectivePrice(amount: nil, range: nil, source: source, confidence: .uncertain,
                                  explanation: fact(statement + " Incompatible evidence prevented a bound.", rule: rule(tariff, observation)))
        }
        return EffectivePrice(
            amount: nil,
            range: lower...upper,
            source: source,
            confidence: .uncertain,
            explanation: fact(statement, rule: rule(tariff, observation))
        )
    }

    private static func referenceCurrency(_ tariff: PersonalTariff) -> CurrencyCode? {
        tariff.components.energyRate?.currency
            ?? tariff.components.sessionFee?.currency
            ?? tariff.components.blockingFee?.perMinuteFee.currency
    }

    private static func compatible(_ money: Money?, with currency: CurrencyCode) -> Money? {
        money?.currency == currency ? money : nil
    }

    private static func compatible(_ fee: BlockingFeeSchedule?, with currency: CurrencyCode) -> BlockingFeeSchedule? {
        guard let fee, fee.perMinuteFee.currency == currency,
              fee.maximumFee?.currency == currency || fee.maximumFee == nil else { return nil }
        return fee
    }

    private static func fill(
        _ value: inout Money?, name: String, from candidate: Money?, currency: CurrencyCode,
        filled: inout [String], mismatches: inout [String]
    ) {
        guard value == nil, let candidate else { return }
        guard candidate.currency == currency else { mismatches.append(name); return }
        value = candidate
        filled.append(name)
    }

    private static func fill(
        _ value: inout BlockingFeeSchedule?, name: String, from candidate: BlockingFeeSchedule?, currency: CurrencyCode,
        filled: inout [String], mismatches: inout [String]
    ) {
        guard value == nil, let candidate else { return }
        guard compatible(candidate, with: currency) != nil else { mismatches.append(name); return }
        value = candidate
        filled.append(name)
    }

    private static func maximumEnergy(in observations: [PriceObservation], tariffs: [PersonalTariff], currency: CurrencyCode) -> Money? {
        maximum(observations.compactMap(\.energyRate) + tariffs.compactMap(\.components.energyRate), currency: currency)
    }

    private static func maximumSession(in observations: [PriceObservation], tariffs: [PersonalTariff], currency: CurrencyCode) -> Money? {
        maximum(observations.compactMap(\.sessionFee) + tariffs.compactMap(\.components.sessionFee), currency: currency)
    }

    private static func maximum(_ values: [Money], currency: CurrencyCode) -> Money? {
        values.filter { $0.currency == currency }.max { $0.minorUnits < $1.minorUnits }
    }

    private static func rule(_ tariff: PersonalTariff?, _ observation: PriceObservation?) -> String {
        if let tariff { return "PersonalTariff(\(tariff.id))" }
        if let observation { return "PriceObservation(\(observation.source.raw))" }
        return "unresolved"
    }

    private static func explanationStatement(
        tariff: PersonalTariff?, observation: PriceObservation?, filled: [String], mismatches: [String], blockingFeeKnown: Bool
    ) -> String {
        var parts: [String]
        if let tariff {
            parts = ["Personal tariff from \(tariff.organization.displayName) won price resolution."]
        } else if let observation {
            parts = ["Price observation from \(observation.source.raw) won price resolution."]
        } else {
            parts = ["No price data available."]
        }
        if !filled.isEmpty { parts.append("Provider observation filled: \(filled.joined(separator: ", ")).") }
        if !mismatches.isEmpty { parts.append("Currency mismatch prevented filling: \(mismatches.joined(separator: ", ")).") }
        parts.append(blockingFeeKnown ? "A conditional blocking fee is reported separately." : "No blocking fee applies.")
        return parts.joined(separator: " ")
    }

    private static func fact(_ statement: String, rule: String) -> PlanExplanation.Fact {
        PlanExplanation.Fact(stage: .priceResolution, statement: statement, appliedRule: rule)
    }
}
