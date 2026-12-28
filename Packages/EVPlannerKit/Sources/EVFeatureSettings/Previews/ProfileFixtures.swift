import Foundation
import EVCore
import EVDomain
import EVApplication

/// Deterministic fixture data for this module's `#Preview`s.
enum ProfileFixtures {
    static let vehicle = VehicleProfile(
        id: VehicleProfileID(),
        name: "Model 3 Long Range",
        usableBatteryCapacity: .kilowattHours(75),
        connectors: [ConnectorCapability(connectorType: .ccs, maxPower: .kilowatts(250))],
        acChargeLimit: .kilowatts(11),
        dcChargeLimit: .kilowatts(250),
        chargingCurve: ChargingCurve(segments: [
            .init(socRange: StateOfCharge(percentage: 0)...StateOfCharge(percentage: 100), maxPower: .kilowatts(200)),
        ]),
        energyModel: EnergyModel(
            consumptionBySpeed: [SpeedConsumptionPoint(speed: .kilometersPerHour(100), consumptionRate: EnergyRate(wattHoursPerKilometer: 160))],
            temperatureModifier: TemperatureModifierCurve(points: [.init(temperature: .init(celsius: 20), multiplier: 1.0)]),
            auxiliaryLoad: .kilowatts(0.8),
            elevationEnergyPerMeterRise: Energy(wattHours: 2.0),
            regenerativeBrakingLimit: .kilowatts(60)
        ),
        defaultReserve: StateOfCharge(percentage: 10)
    )

    static let tariff = PersonalTariff(
        id: PersonalTariffID(),
        organization: OrganizationIdentity(id: "voltpark", displayName: "Voltpark", role: .chargePointOperator),
        countryScope: nil,
        components: TariffComponents(energyRate: Money(minorUnits: 39, currency: CurrencyCode(raw: "EUR")), sessionFee: nil, blockingFee: nil),
        validity: nil,
        priority: 1
    )

    static let countryPolicy = CountryChargingPolicy(
        id: CountryChargingPolicyID(),
        country: ISOCountryCode(raw: "DE"),
        preferred: [],
        allowed: [],
        excluded: [],
        roamingConstraint: nil,
        rankingWeight: 1.0,
        fallbackBehavior: .permissive
    )

    @MainActor
    static func profileModel(vehicles: [VehicleProfile] = [vehicle], tariffs: [PersonalTariff] = [tariff], policies: [CountryChargingPolicy] = [countryPolicy]) -> ProfileModel {
        ProfileModel(
            vehicleProfiles: PreviewVehicleProfileRepository(profiles: vehicles),
            personalTariffs: PreviewTariffRepository(tariffs: tariffs),
            chargingPolicies: PreviewPolicyRepository(policies: policies),
            userPreferences: PreviewUserPreferencesRepository()
        )
    }
}

private struct PreviewUserPreferencesRepository: UserPreferencesRepository {
    func fetchPreferences() async throws -> UserPreferences { UserPreferences() }
    func save(_ preferences: UserPreferences) async throws {}
}

private struct PreviewVehicleProfileRepository: VehicleProfileRepository {
    let profiles: [VehicleProfile]
    func save(_ profile: VehicleProfile) async throws {}
    func fetch(id: VehicleProfileID) async throws -> VehicleProfile? { profiles.first { $0.id == id } }
    func fetchAll() async throws -> [VehicleProfile] { profiles }
    func delete(id: VehicleProfileID) async throws {}
}

private struct PreviewTariffRepository: PersonalTariffRepository {
    let tariffs: [PersonalTariff]
    func save(_ tariff: PersonalTariff) async throws {}
    func fetch(id: PersonalTariffID) async throws -> PersonalTariff? { tariffs.first { $0.id == id } }
    func fetchAll() async throws -> [PersonalTariff] { tariffs }
    func delete(id: PersonalTariffID) async throws {}
}

private struct PreviewPolicyRepository: CountryChargingPolicyRepository {
    let policies: [CountryChargingPolicy]
    func save(_ policy: CountryChargingPolicy) async throws {}
    func fetch(id: CountryChargingPolicyID) async throws -> CountryChargingPolicy? { policies.first { $0.id == id } }
    func fetchAll() async throws -> [CountryChargingPolicy] { policies }
    func delete(id: CountryChargingPolicyID) async throws {}
}
