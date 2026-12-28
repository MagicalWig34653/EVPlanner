import EVApplication
import EVCore
import EVDomain
import Foundation

/// Enforces ADR-0019's strict 24-hour cache ceiling. `ttl` is a fixed
/// constant with no injection point — this app's own ceiling, never derived
/// from any upstream cache-control hint GoingElectric's response might carry.
public struct GoingElectricCache: Sendable {
    public static let ttl: TimeInterval = ChargingDataAgePolicy.cacheTTL.seconds

    private let storage: any ChargingStationCachePort
    private let clock: any ClockProviding

    public init(storage: any ChargingStationCachePort, clock: any ClockProviding) {
        self.storage = storage
        self.clock = clock
    }

    public func store(_ stations: [ChargingStation], fetchedAt: Date) async throws {
        let expiresAt = fetchedAt.addingTimeInterval(Self.ttl)
        try await storage.store(stations.map {
            CachedChargingStation(station: $0, fetchedAt: fetchedAt, expiresAt: expiresAt)
        })
    }

    public func fetch(upstreamIDs: [String]) async throws -> [ChargingStation] {
        try await storage.fetch(upstreamIDs: upstreamIDs, asOf: clock.now).map(\.station)
    }

    public func fetch(near coordinate: Coordinate, radius: Distance) async throws -> [ChargingStation] {
        try await storage.fetch(near: coordinate, radius: radius, asOf: clock.now).map(\.station)
    }

    public func deleteExpired() async throws {
        try await storage.deleteExpired(asOf: clock.now)
    }

    public func deleteAll() async throws {
        try await storage.deleteAll()
    }
}
