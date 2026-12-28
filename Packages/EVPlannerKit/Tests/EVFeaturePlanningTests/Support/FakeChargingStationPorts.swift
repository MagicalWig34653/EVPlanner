import EVApplication
import EVCore
import EVDomain
import Foundation

actor FakeChargingStationPort: ChargingStationPort {
    enum Behavior: @unchecked Sendable {
        case result(Result<[ChargingStation], Error>)
        case uncancellable
    }

    struct Call: Sendable, Equatable {
        let coordinate: Coordinate
        let radius: Distance
        let connectors: [ConnectorType]
    }

    private var behavior: Behavior
    private(set) var calls: [Call] = []
    private var pendingContinuations: [CheckedContinuation<[ChargingStation], Error>] = []

    init(result: Result<[ChargingStation], Error>) { behavior = .result(result) }
    init(behavior: Behavior) { self.behavior = behavior }

    func setBehavior(_ behavior: Behavior) { self.behavior = behavior }

    func resumeUncancellable(with result: Result<[ChargingStation], Error>) {
        guard !pendingContinuations.isEmpty else { return }
        pendingContinuations.removeFirst().resume(with: result)
    }

    func stations(nearby coordinate: Coordinate, radius: Distance, connectors: [ConnectorType]) async throws -> [ChargingStation] {
        calls.append(Call(coordinate: coordinate, radius: radius, connectors: connectors))
        switch behavior {
        case let .result(result):
            return try result.get()
        case .uncancellable:
            return try await withCheckedThrowingContinuation { continuation in
                pendingContinuations.append(continuation)
            }
        }
    }

    /// Not exercised by this fake's existing consumer (`ChargingStationsModel`)
    /// — Slice 7's corridor tests use their own self-contained fake instead.
    /// Stubbed only so this type keeps conforming to the widened
    /// `ChargingStationPort`.
    func stations(inCorridor corridor: RouteCorridor, connectors: [ConnectorType]) async throws -> [ChargingStation] {
        []
    }

    func station(id upstreamID: String) async throws -> ChargingStation? { nil }
}

actor FakeChargingStationCache: ChargingStationCachePort {
    func store(_ entries: [CachedChargingStation]) async throws {}
    func fetch(upstreamIDs: [String], asOf now: Date) async throws -> [CachedChargingStation] { [] }
    func fetch(near coordinate: Coordinate, radius: Distance, asOf now: Date) async throws -> [CachedChargingStation] { [] }
    func deleteExpired(asOf now: Date) async throws {}
    func deleteAll() async throws {}
}

struct FakeChargingClock: ClockProviding {
    let now: Date
}
