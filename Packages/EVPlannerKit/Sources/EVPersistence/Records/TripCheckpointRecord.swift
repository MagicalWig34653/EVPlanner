import EVCore
import EVDomain
import Foundation
import SwiftData

/// `SyncedStore` record for `TripCheckpoint` — the synced projection of
/// `ActiveTrip` (`04-PERSISTENCE-AND-SYNC.md`). Immutable once written, like
/// `TripPlanRevisionRecord`: no `update(from:)`, only inserts.
@Model
public final class TripCheckpointRecord {
    public var id: UUID = UUID()
    public var tripPlanID: UUID = UUID()
    public var recordedAt: Date = Date.distantPast
    public var schemaVersion: Int = TripCheckpointRecord.currentSchemaVersion
    @Attribute(.externalStorage) public var payload: Data = Data()

    public init(id: UUID, tripPlanID: UUID, recordedAt: Date, schemaVersion: Int, payload: Data) {
        self.id = id
        self.tripPlanID = tripPlanID
        self.recordedAt = recordedAt
        self.schemaVersion = schemaVersion
        self.payload = payload
    }
}

extension TripCheckpointRecord {
    static let currentSchemaVersion = 1

    static func makeRecord(from domain: TripCheckpoint) throws -> TripCheckpointRecord {
        TripCheckpointRecord(
            id: domain.id.rawValue,
            tripPlanID: domain.tripPlanID.rawValue,
            recordedAt: domain.recordedAt,
            schemaVersion: currentSchemaVersion,
            payload: try encode(domain)
        )
    }

    func toDomain() throws -> TripCheckpoint {
        guard schemaVersion == Self.currentSchemaVersion else {
            throw PersistenceError.unknownSchemaVersion(schemaVersion)
        }
        let decoded: TripCheckpoint
        do {
            decoded = try JSONDecoder().decode(TripCheckpoint.self, from: payload)
        } catch {
            throw PersistenceError.decodingFailed("TripCheckpoint: \(error)")
        }
        // A Codex review found this ignored the `id`/`tripPlanID`/
        // `recordedAt` columns after using them to select and order records
        // (`fetchLatest(forPlan:)` sorts by the `recordedAt` column) — a
        // payload disagreeing with those columns would be returned as if it
        // matched the identity/ordering that selected it.
        guard decoded.id.rawValue == id, decoded.tripPlanID.rawValue == tripPlanID, decoded.recordedAt == recordedAt else {
            throw PersistenceError.invalidRecord(
                "TripCheckpointRecord payload identity/timestamp does not match record columns (id: \(id), tripPlanID: \(tripPlanID), recordedAt: \(recordedAt))"
            )
        }
        return decoded
    }

    private static func encode(_ domain: TripCheckpoint) throws -> Data {
        do {
            return try JSONEncoder().encode(domain)
        } catch {
            throw PersistenceError.encodingFailed("TripCheckpoint: \(error)")
        }
    }
}
