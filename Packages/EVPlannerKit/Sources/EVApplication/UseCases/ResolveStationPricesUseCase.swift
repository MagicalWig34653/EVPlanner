import EVCore
import EVDomain
import Foundation

/// Resolves an `EffectivePrice` per station for standalone browsing (map
/// markers, station detail) — outside `PlanTripUseCase`'s planning pipeline,
/// which is the only other caller of `EffectivePriceResolver`. This wraps
/// that same resolver; it introduces no new pricing rule.
///
/// the design target (mockups not in this repository) shows a price on nearly every marker, but this
/// codebase has no price-observation pipeline (`PriceObservation` has no
/// producer anywhere; `PlanTripUseCase` itself always resolves with
/// `observations: []`). A resolved amount here can therefore only ever come
/// from a `PersonalTariff` the user entered themselves — for every other
/// station this correctly, honestly returns a price-less `EffectivePrice`
/// (CLAUDE.md: "Never silently invent a charger"; never fabricate a number).
public struct ResolveStationPricesUseCase: Sendable {
    private let personalTariffs: PersonalTariffRepository

    public init(personalTariffs: PersonalTariffRepository) {
        self.personalTariffs = personalTariffs
    }

    /// - Parameter country: The country every station in `stations` should be
    ///   priced against. `nil` means "unknown" (a map viewport can span
    ///   several countries and reverse-geocoding every visible station on
    ///   every pan is prohibitively expensive) — country-scoped personal
    ///   tariffs correctly do not apply in that case, but tariffs with no
    ///   country scope still do. Callers that already know one station's
    ///   country (station detail, after a single reverse-geocode) should pass
    ///   it so country-scoped tariffs can apply too.
    public func prices(
        for stations: [ChargingStation],
        country: ISOCountryCode?,
        asOf now: Date
    ) async throws -> [ChargingSiteID: EffectivePrice] {
        let tariffs = try await personalTariffs.fetchAll()
        guard !tariffs.isEmpty else { return [:] }

        var result: [ChargingSiteID: EffectivePrice] = [:]
        for station in stations {
            result[station.id] = EffectivePriceResolver.resolve(
                candidateCountry: country,
                candidateOrganizations: [station.operatorIdentity] + station.mobilityProviders,
                observations: [],
                tariffs: tariffs,
                asOf: now
            )
        }
        return result
    }
}
