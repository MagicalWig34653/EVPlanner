import EVApplication
import EVCore
import EVDomain
import Foundation
import SwiftData

/// `LocalStore` record for a cached `ChargingStation` fetched from an
/// external provider (ADR-0019: never synced via CloudKit, strict 24h TTL
/// enforced by the caller — this record only stores whatever `fetchedAt`/
/// `expiresAt` it's given, per ChargingStationCachePort's contract).
/// `latitude`/`longitude` are plain columns (not `Coordinate`, which SwiftData
/// cannot store natively) so `fetch(near:radius:asOf:)` can narrow candidates
/// before decoding every payload.
@Model
public final class ChargingStationCacheRecord {
    public var upstreamStationID: String = ""
    public var latitude: Double = 0
    public var longitude: Double = 0
    public var fetchedAt: Date = Date.distantPast
    public var expiresAt: Date = Date.distantPast
    public var schemaVersion: Int = ChargingStationCacheRecord.currentSchemaVersion
    @Attribute(.externalStorage) public var payload: Data = Data()

    public init(
        upstreamStationID: String,
        latitude: Double,
        longitude: Double,
        fetchedAt: Date,
        expiresAt: Date,
        schemaVersion: Int,
        payload: Data
    ) {
        self.upstreamStationID = upstreamStationID
        self.latitude = latitude
        self.longitude = longitude
        self.fetchedAt = fetchedAt
        self.expiresAt = expiresAt
        self.schemaVersion = schemaVersion
        self.payload = payload
    }
}

extension ChargingStationCacheRecord {
    static let currentSchemaVersion = 1

    static func makeRecord(from entry: CachedChargingStation) throws -> ChargingStationCacheRecord {
        guard let upstreamStationID = entry.station.observations.first?.upstreamStationID else {
            throw PersistenceError.invalidRecord(
                "CachedChargingStation has no observations to derive upstreamStationID from"
            )
        }
        return ChargingStationCacheRecord(
            upstreamStationID: upstreamStationID,
            latitude: entry.station.coordinate.latitude,
            longitude: entry.station.coordinate.longitude,
            fetchedAt: entry.fetchedAt,
            expiresAt: entry.expiresAt,
            schemaVersion: currentSchemaVersion,
            payload: try encode(entry.station)
        )
    }

    func update(from entry: CachedChargingStation) throws {
        guard let upstreamStationID = entry.station.observations.first?.upstreamStationID else {
            throw PersistenceError.invalidRecord(
                "CachedChargingStation has no observations to derive upstreamStationID from"
            )
        }
        self.upstreamStationID = upstreamStationID
        latitude = entry.station.coordinate.latitude
        longitude = entry.station.coordinate.longitude
        fetchedAt = entry.fetchedAt
        expiresAt = entry.expiresAt
        schemaVersion = Self.currentSchemaVersion
        payload = try Self.encode(entry.station)
    }

    func toDomain() throws -> CachedChargingStation {
        guard schemaVersion == Self.currentSchemaVersion else {
            throw PersistenceError.unknownSchemaVersion(schemaVersion)
        }
        let decoded: ChargingStation
        do {
            decoded = try JSONDecoder().decode(ChargingStation.self, from: payload)
        } catch {
            throw PersistenceError.decodingFailed("ChargingStation: \(error)")
        }
        guard decoded.observations.first?.upstreamStationID == upstreamStationID else {
            throw PersistenceError.invalidRecord(
                "ChargingStationCacheRecord payload identity does not match upstreamStationID column \(upstreamStationID)"
            )
        }
        return CachedChargingStation(station: decoded, fetchedAt: fetchedAt, expiresAt: expiresAt)
    }

    private static func encode(_ station: ChargingStation) throws -> Data {
        do {
            return try JSONEncoder().encode(station)
        } catch {
            throw PersistenceError.encodingFailed("ChargingStation: \(error)")
        }
    }
}
