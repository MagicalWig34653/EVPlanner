import EVApplication
import EVCore
import EVDomain

actor FakeVehicleProfileRepository: VehicleProfileRepository {
    enum Call: Sendable, Equatable {
        case save(VehicleProfileID)
        case fetch(VehicleProfileID)
        case fetchAll
        case delete(VehicleProfileID)
    }

    private var profiles: [VehicleProfileID: VehicleProfile]
    private let failure: (any Error & Sendable)?
    private(set) var calls: [Call] = []

    init(profiles: [VehicleProfile] = [], failure: (any Error & Sendable)? = nil) {
        self.profiles = Dictionary(uniqueKeysWithValues: profiles.map { ($0.id, $0) })
        self.failure = failure
    }

    func save(_ profile: VehicleProfile) async throws {
        calls.append(.save(profile.id))
        if let failure { throw failure }
        profiles[profile.id] = profile
    }

    func fetch(id: VehicleProfileID) async throws -> VehicleProfile? {
        calls.append(.fetch(id))
        if let failure { throw failure }
        return profiles[id]
    }

    func fetchAll() async throws -> [VehicleProfile] {
        calls.append(.fetchAll)
        if let failure { throw failure }
        return Array(profiles.values)
    }

    func delete(id: VehicleProfileID) async throws {
        calls.append(.delete(id))
        if let failure { throw failure }
        profiles[id] = nil
    }
}
