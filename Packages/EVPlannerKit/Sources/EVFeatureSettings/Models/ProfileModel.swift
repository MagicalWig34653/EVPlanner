import Observation
import EVApplication
import EVCore
import EVDomain

@MainActor
@Observable
public final class ProfileModel {
    public enum State: Sendable, Equatable {
        case idle
        case loading
        case loaded
        case failed(String)
    }

    public private(set) var state: State = .idle
    public private(set) var vehicles: [VehicleProfile] = []
    public private(set) var tariffs: [PersonalTariff] = []
    public private(set) var countryPolicies: [CountryChargingPolicy] = []
    public private(set) var selectedVehicleID: VehicleProfileID?
    public var preferences: UserPreferences = UserPreferences()
    public private(set) var preferencesSaveError: String?

    private let vehicleProfiles: VehicleProfileRepository
    private let personalTariffs: PersonalTariffRepository
    private let chargingPolicies: CountryChargingPolicyRepository
    private let userPreferences: UserPreferencesRepository

    public init(
        vehicleProfiles: VehicleProfileRepository,
        personalTariffs: PersonalTariffRepository,
        chargingPolicies: CountryChargingPolicyRepository,
        userPreferences: UserPreferencesRepository
    ) {
        self.vehicleProfiles = vehicleProfiles
        self.personalTariffs = personalTariffs
        self.chargingPolicies = chargingPolicies
        self.userPreferences = userPreferences
    }

    public func load() async {
        state = .loading
        do {
            async let loadedVehicles = vehicleProfiles.fetchAll()
            async let loadedTariffs = personalTariffs.fetchAll()
            async let loadedPolicies = chargingPolicies.fetchAll()
            async let loadedPreferences = userPreferences.fetchPreferences()
            let (vehicles, tariffs, policies, preferences) = try await (loadedVehicles, loadedTariffs, loadedPolicies, loadedPreferences)
            self.vehicles = vehicles.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            self.tariffs = tariffs.sorted { $0.priority < $1.priority }
            self.countryPolicies = policies.sorted { $0.country.raw < $1.country.raw }
            self.preferences = preferences
            if let stored = preferences.selectedVehicleID, vehicles.contains(where: { $0.id == stored }) {
                selectedVehicleID = stored
            }
            // Bug fix (this pass): must select from the just-sorted
            // `self.vehicles`, not the raw `vehicles` tuple element, whose
            // order is the repository's own (here: `Dictionary` iteration,
            // which is not deterministic) - selecting from it made the
            // default-vehicle choice flaky rather than "alphabetically
            // first," caught by `ProfileModelTests`.
            if !self.vehicles.contains(where: { $0.id == selectedVehicleID }) {
                selectedVehicleID = self.vehicles.first?.id
            }
            state = .loaded
        } catch is CancellationError {
            state = .idle
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    public func savePreferences() async {
        preferencesSaveError = nil
        do { try await userPreferences.save(preferences) }
        catch { preferencesSaveError = error.localizedDescription }
    }

    public func clearSaveError() {
        preferencesSaveError = nil
    }

    public func selectVehicle(id: VehicleProfileID) async {
        guard vehicles.contains(where: { $0.id == id }) else { return }
        selectedVehicleID = id
        // Kept on `preferences` too, so a later `savePreferences()` cannot undo it.
        preferences.selectedVehicleID = id
        do {
            // Writes only the choice, not unsaved edits of other preferences.
            var stored = try await userPreferences.fetchPreferences()
            stored.selectedVehicleID = id
            try await userPreferences.save(stored)
        } catch {
            preferencesSaveError = error.localizedDescription
        }
    }

    /// Creates a car (`id == nil`, which also selects it) or changes an existing one.
    @discardableResult
    public func saveVehicle(_ specification: VehicleSpecification, id: VehicleProfileID?) async -> Bool {
        guard specification.isValid else { return false }
        let previous = vehicles.first { $0.id == id }
        let profile = VehicleProfile(id: id ?? VehicleProfileID(), specification: specification, defaultReserve: previous?.defaultReserve)
        do {
            try await vehicleProfiles.save(profile)
        } catch {
            preferencesSaveError = error.localizedDescription
            return false
        }
        vehicles = (vehicles.filter { $0.id != profile.id } + [profile])
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        if previous == nil { await selectVehicle(id: profile.id) }
        return true
    }
}
