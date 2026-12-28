import EVCore
import EVDomain
import EVApplication

actor FakeVehicleProfileRepository: VehicleProfileRepository {
    private var profiles: [VehicleProfileID: VehicleProfile]
    private(set) var savedProfiles: [VehicleProfile] = []

    init(profiles: [VehicleProfile] = []) {
        self.profiles = Dictionary(uniqueKeysWithValues: profiles.map { ($0.id, $0) })
    }

    func save(_ profile: VehicleProfile) async throws {
        savedProfiles.append(profile)
        profiles[profile.id] = profile
    }

    func fetch(id: VehicleProfileID) async throws -> VehicleProfile? {
        profiles[id]
    }

    func fetchAll() async throws -> [VehicleProfile] {
        Array(profiles.values)
    }

    func delete(id: VehicleProfileID) async throws {
        profiles[id] = nil
    }
}
