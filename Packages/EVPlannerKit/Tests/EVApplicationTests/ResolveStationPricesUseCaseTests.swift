import EVCore
import EVDomain
import Foundation
import Testing
@testable import EVApplication

@Suite("ResolveStationPricesUseCase")
struct ResolveStationPricesUseCaseTests {
    @Test func noTariffsResolvesNoPricesAtAll() async throws {
        let useCase = ResolveStationPricesUseCase(personalTariffs: FakeTariffRepository(tariffs: []))
        let result = try await useCase.prices(for: [station(operatorID: "voltpark")], country: nil, asOf: now)
        #expect(result.isEmpty)
    }

    @Test func matchingGlobalTariffResolvesAPrice() async throws {
        let tariff = tariff(organizationID: "voltpark", countryScope: nil)
        let useCase = ResolveStationPricesUseCase(personalTariffs: FakeTariffRepository(tariffs: [tariff]))
        let station = station(operatorID: "voltpark")

        let result = try await useCase.prices(for: [station], country: nil, asOf: now)

        #expect(result[station.id]?.amount != nil)
        #expect(result[station.id]?.source == .personalTariff)
    }

    @Test func unrelatedOperatorNeverResolvesAPrice() async throws {
        let tariff = tariff(organizationID: "voltpark", countryScope: nil)
        let useCase = ResolveStationPricesUseCase(personalTariffs: FakeTariffRepository(tariffs: [tariff]))
        let station = station(operatorID: "amperia")

        let result = try await useCase.prices(for: [station], country: nil, asOf: now)

        #expect(result[station.id]?.amount == nil)
        #expect(result[station.id]?.range == nil)
    }

    /// The map-viewport caller passes `country: nil` deliberately (spans can
    /// cross borders; reverse-geocoding every visible station per pan is not
    /// viable) — a country-scoped tariff must not apply there, unlike a
    /// station-detail caller that resolved the one station's real country.
    @Test func countryScopedTariffDoesNotApplyWhenCallerPassesNilCountry() async throws {
        let tariff = tariff(organizationID: "voltpark", countryScope: ISOCountryCode(raw: "DE"))
        let useCase = ResolveStationPricesUseCase(personalTariffs: FakeTariffRepository(tariffs: [tariff]))
        let station = station(operatorID: "voltpark")

        let result = try await useCase.prices(for: [station], country: nil, asOf: now)

        #expect(result[station.id]?.amount == nil)
    }

    @Test func countryScopedTariffAppliesWhenCallerResolvedTheStationsCountry() async throws {
        let tariff = tariff(organizationID: "voltpark", countryScope: ISOCountryCode(raw: "DE"))
        let useCase = ResolveStationPricesUseCase(personalTariffs: FakeTariffRepository(tariffs: [tariff]))
        let station = station(operatorID: "voltpark")

        let result = try await useCase.prices(for: [station], country: ISOCountryCode(raw: "DE"), asOf: now)

        #expect(result[station.id]?.amount != nil)
    }

    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func station(operatorID: String) -> ChargingStation {
        let source = ChargingDataObservation.SourceID(raw: "goingelectric")
        return ChargingStation(
            id: ChargingSiteID(),
            coordinate: Coordinate(latitude: 53.55, longitude: 10.0),
            operatorIdentity: OrganizationIdentity(id: operatorID, displayName: operatorID, role: .chargePointOperator),
            connectors: [ConnectorCapability(connectorType: .ccs, maxPower: .kilowatts(150))],
            accessRestriction: .publicAccess,
            observations: [.init(source: source, upstreamStationID: "1", fetchedAt: now, freshness: .fresh, detailURL: nil)],
            identity: ChargingSiteIdentity(confidence: .verified, mergedFrom: [source])
        )
    }

    private func tariff(organizationID: String, countryScope: ISOCountryCode?) -> PersonalTariff {
        PersonalTariff(
            id: PersonalTariffID(),
            organization: OrganizationIdentity(id: organizationID, displayName: organizationID, role: .chargePointOperator),
            countryScope: countryScope,
            components: TariffComponents(
                energyRate: Money(minorUnits: 4_500, currency: CurrencyCode(raw: "EUR")),
                sessionFee: Money(minorUnits: 0, currency: CurrencyCode(raw: "EUR")),
                blockingFee: nil
            ),
            validity: nil,
            priority: 0
        )
    }
}

private struct FakeTariffRepository: PersonalTariffRepository {
    let tariffs: [PersonalTariff]
    func save(_ tariff: PersonalTariff) async throws {}
    func fetch(id: PersonalTariffID) async throws -> PersonalTariff? { tariffs.first { $0.id == id } }
    func fetchAll() async throws -> [PersonalTariff] { tariffs }
    func delete(id: PersonalTariffID) async throws {}
}
