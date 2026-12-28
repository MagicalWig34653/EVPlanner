import EVApplication
import EVCore
import EVDomain
import Foundation
import Testing
@testable import EVFeatureSettings

@Suite("ProfileModel")
@MainActor
struct ProfileModelTests {
    @Test func loadPopulatesSortedVehiclesTariffsAndPoliciesAndSelectsAVehicle() async {
        let vehicleA = vehicle(name: "Zephyr")
        let vehicleB = vehicle(name: "Astra")
        let tariffLow = tariff(priority: 5)
        let tariffHigh = tariff(priority: 1)
        let policyDE = policy(country: "DE")
        let policyAT = policy(country: "AT")

        let model = ProfileModel(
            vehicleProfiles: FakeVehicleProfileRepository(profiles: [vehicleA, vehicleB]),
            personalTariffs: FakeTariffRepository(tariffs: [tariffLow, tariffHigh]),
            chargingPolicies: FakePolicyRepository(policies: [policyDE, policyAT]),
            userPreferences: FakeUserPreferencesRepository()
        )

        #expect(model.state == .idle)
        await model.load()

        #expect(model.state == .loaded)
        #expect(model.vehicles.map(\.name) == ["Astra", "Zephyr"])
        #expect(model.tariffs.map(\.priority) == [1, 5])
        #expect(model.countryPolicies.map(\.country.raw) == ["AT", "DE"])
        #expect(model.selectedVehicleID == vehicleB.id)
        #expect(model.preferences == UserPreferences())
    }

    @Test func loadFailureIsSurfacedAsATypedFailedState() async {
        let model = ProfileModel(
            vehicleProfiles: FakeVehicleProfileRepository(fetchAllError: RepositoryError.notFound),
            personalTariffs: FakeTariffRepository(tariffs: []),
            chargingPolicies: FakePolicyRepository(policies: []),
            userPreferences: FakeUserPreferencesRepository()
        )

        await model.load()

        guard case .failed = model.state else {
            Issue.record("Expected failed state")
            return
        }
    }

    @Test func selectVehicleOnlyAcceptsAKnownID() async {
        let vehicleA = vehicle(name: "Astra")
        let model = ProfileModel(
            vehicleProfiles: FakeVehicleProfileRepository(profiles: [vehicleA]),
            personalTariffs: FakeTariffRepository(tariffs: []),
            chargingPolicies: FakePolicyRepository(policies: []),
            userPreferences: FakeUserPreferencesRepository()
        )
        await model.load()
        #expect(model.selectedVehicleID == vehicleA.id)

        await model.selectVehicle(id: VehicleProfileID())
        #expect(model.selectedVehicleID == vehicleA.id)

        await model.selectVehicle(id: vehicleA.id)
        #expect(model.selectedVehicleID == vehicleA.id)
    }

    @Test func loadAndSaveRoundTripsPreferences() async {
        let initial = UserPreferences(
            navigation: NavigationPreferences(avoidsTolls: true),
            map: MapPreferences(displayMode: .hybrid, showsTraffic: true)
        )
        let repository = FakeUserPreferencesRepository(preferences: initial)
        let model = ProfileModel(
            vehicleProfiles: FakeVehicleProfileRepository(),
            personalTariffs: FakeTariffRepository(tariffs: []),
            chargingPolicies: FakePolicyRepository(policies: []),
            userPreferences: repository
        )

        await model.load()
        #expect(model.preferences == initial)
        model.preferences.navigation.avoidsHighways = true
        await model.savePreferences()
        #expect(await repository.savedPreferences?.navigation.avoidsHighways == true)
        #expect(model.preferencesSaveError == nil)
    }

    @Test func savingANewCarPersistsItAndSelectsIt() async throws {
        let existing = vehicle(name: "Astra")
        let vehicles = FakeVehicleProfileRepository(profiles: [existing])
        let preferences = FakeUserPreferencesRepository()
        let model = makeModel(vehicles: vehicles, preferences: preferences)
        await model.load()

        let saved = await model.saveVehicle(specification(name: "Zoe"), id: nil)

        #expect(saved)
        #expect(model.vehicles.map(\.name) == ["Astra", "Zoe"])
        let new = try #require(model.vehicles.last)
        #expect(model.selectedVehicleID == new.id)
        #expect(try await vehicles.fetch(id: new.id) == new)
        #expect(await preferences.savedPreferences?.selectedVehicleID == new.id)
    }

    @Test func editingACarKeepsItsIdentityAndTheSelection() async throws {
        let first = vehicle(name: "Astra")
        let second = vehicle(name: "Zephyr")
        let model = makeModel(vehicles: FakeVehicleProfileRepository(profiles: [first, second]), preferences: FakeUserPreferencesRepository())
        await model.load()

        let saved = await model.saveVehicle(specification(name: "Zephyr 2"), id: second.id)

        #expect(saved)
        #expect(model.vehicles.map(\.name) == ["Astra", "Zephyr 2"])
        #expect(model.vehicles.last?.id == second.id)
        #expect(model.selectedVehicleID == first.id)
    }

    @Test func anInvalidSpecificationIsNotSaved() async {
        let model = makeModel(vehicles: FakeVehicleProfileRepository(), preferences: FakeUserPreferencesRepository())
        await model.load()

        let saved = await model.saveVehicle(specification(name: ""), id: nil)

        #expect(!saved)
        #expect(model.vehicles.isEmpty)
    }

    @Test func theChosenCarSurvivesARestart() async {
        let first = vehicle(name: "Astra")
        let second = vehicle(name: "Zephyr")
        let vehicles = FakeVehicleProfileRepository(profiles: [first, second])
        let preferences = FakeUserPreferencesRepository()
        let model = makeModel(vehicles: vehicles, preferences: preferences)
        await model.load()
        await model.selectVehicle(id: second.id)

        let restarted = makeModel(vehicles: vehicles, preferences: preferences)
        await restarted.load()

        #expect(restarted.selectedVehicleID == second.id)
    }

    private func makeModel(vehicles: FakeVehicleProfileRepository, preferences: FakeUserPreferencesRepository) -> ProfileModel {
        ProfileModel(
            vehicleProfiles: vehicles,
            personalTariffs: FakeTariffRepository(tariffs: []),
            chargingPolicies: FakePolicyRepository(policies: []),
            userPreferences: preferences
        )
    }

    private func specification(name: String) -> VehicleSpecification {
        VehicleSpecification(
            name: name, usableBatteryCapacity: .kilowattHours(52), consumption: EnergyRate(wattHoursPerKilometer: 170),
            dcChargeLimit: .kilowatts(100), acChargeLimit: .kilowatts(22), connectors: [.ccs, .type2]
        )
    }

    private func vehicle(name: String) -> VehicleProfile {
        VehicleProfile(
            id: VehicleProfileID(),
            name: name,
            usableBatteryCapacity: .kilowattHours(60),
            connectors: [ConnectorCapability(connectorType: .ccs, maxPower: .kilowatts(150))],
            acChargeLimit: .kilowatts(11),
            dcChargeLimit: .kilowatts(150),
            chargingCurve: ChargingCurve(segments: [
                .init(socRange: StateOfCharge(percentage: 0)...StateOfCharge(percentage: 100), maxPower: .kilowatts(150)),
            ]),
            energyModel: EnergyModel(
                consumptionBySpeed: [
                    SpeedConsumptionPoint(speed: .kilometersPerHour(100), consumptionRate: EnergyRate(wattHoursPerKilometer: 170)),
                ],
                temperatureModifier: TemperatureModifierCurve(points: [
                    .init(temperature: .init(celsius: 20), multiplier: 1.0),
                ]),
                auxiliaryLoad: .kilowatts(0.8),
                elevationEnergyPerMeterRise: Energy(wattHours: 2.0),
                regenerativeBrakingLimit: .kilowatts(50)
            ),
            defaultReserve: StateOfCharge(percentage: 10)
        )
    }

    private func tariff(priority: Int) -> PersonalTariff {
        PersonalTariff(
            id: PersonalTariffID(),
            organization: OrganizationIdentity(id: "op", displayName: "Operator", role: .chargePointOperator),
            countryScope: nil,
            components: TariffComponents(energyRate: nil, sessionFee: nil, blockingFee: nil),
            validity: nil,
            priority: priority
        )
    }

    private func policy(country: String) -> CountryChargingPolicy {
        CountryChargingPolicy(
            id: CountryChargingPolicyID(),
            country: ISOCountryCode(raw: country),
            preferred: [],
            allowed: [],
            excluded: [],
            roamingConstraint: nil,
            rankingWeight: 1.0,
            fallbackBehavior: .permissive
        )
    }
}

private actor FakeUserPreferencesRepository: UserPreferencesRepository {
    private var preferences: UserPreferences
    private(set) var savedPreferences: UserPreferences?

    init(preferences: UserPreferences = UserPreferences()) { self.preferences = preferences }
    func fetchPreferences() async throws -> UserPreferences { preferences }
    func save(_ preferences: UserPreferences) async throws {
        self.preferences = preferences
        savedPreferences = preferences
    }
}

private actor FakeVehicleProfileRepository: VehicleProfileRepository {
    private var profiles: [VehicleProfileID: VehicleProfile]
    private let fetchAllError: Error?

    init(profiles: [VehicleProfile] = [], fetchAllError: Error? = nil) {
        self.profiles = Dictionary(uniqueKeysWithValues: profiles.map { ($0.id, $0) })
        self.fetchAllError = fetchAllError
    }

    func save(_ profile: VehicleProfile) async throws { profiles[profile.id] = profile }
    func fetch(id: VehicleProfileID) async throws -> VehicleProfile? { profiles[id] }
    func fetchAll() async throws -> [VehicleProfile] {
        if let fetchAllError { throw fetchAllError }
        return Array(profiles.values)
    }
    func delete(id: VehicleProfileID) async throws { profiles[id] = nil }
}

private actor FakeTariffRepository: PersonalTariffRepository {
    private var tariffs: [PersonalTariffID: PersonalTariff]

    init(tariffs: [PersonalTariff]) {
        self.tariffs = Dictionary(uniqueKeysWithValues: tariffs.map { ($0.id, $0) })
    }

    func save(_ tariff: PersonalTariff) async throws { tariffs[tariff.id] = tariff }
    func fetch(id: PersonalTariffID) async throws -> PersonalTariff? { tariffs[id] }
    func fetchAll() async throws -> [PersonalTariff] { Array(tariffs.values) }
    func delete(id: PersonalTariffID) async throws { tariffs[id] = nil }
}

private actor FakePolicyRepository: CountryChargingPolicyRepository {
    private var policies: [CountryChargingPolicyID: CountryChargingPolicy]

    init(policies: [CountryChargingPolicy]) {
        self.policies = Dictionary(uniqueKeysWithValues: policies.map { ($0.id, $0) })
    }

    func save(_ policy: CountryChargingPolicy) async throws { policies[policy.id] = policy }
    func fetch(id: CountryChargingPolicyID) async throws -> CountryChargingPolicy? { policies[id] }
    func fetchAll() async throws -> [CountryChargingPolicy] { Array(policies.values) }
    func delete(id: CountryChargingPolicyID) async throws { policies[id] = nil }
}
