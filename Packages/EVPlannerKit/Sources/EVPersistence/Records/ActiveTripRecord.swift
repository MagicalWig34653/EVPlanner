import EVCore
import EVDomain
import Foundation
import SwiftData

/// `LocalStore` record for `ActiveTrip` — never synced (ADR-0006,
/// `04-PERSISTENCE-AND-SYNC.md`'s "Why ActiveTrip stays local"). `state` is an
/// enum with associated values, which `@Model` cannot represent as a native
/// attribute, so the whole domain value is encoded into `payload`; `id`/
/// `tripPlanID` stay real columns for lookup by either key.
@Model
public final class ActiveTripRecord {
    public var id: UUID = UUID()
    public var tripPlanID: UUID = UUID()
    public var schemaVersion: Int = ActiveTripRecord.currentSchemaVersion
    @Attribute(.externalStorage) public var payload: Data = Data()

    public init(id: UUID, tripPlanID: UUID, schemaVersion: Int, payload: Data) {
        self.id = id
        self.tripPlanID = tripPlanID
        self.schemaVersion = schemaVersion
        self.payload = payload
    }
}

extension ActiveTripRecord {
    static let currentSchemaVersion = 1

    static func makeRecord(from domain: ActiveTrip) throws -> ActiveTripRecord {
        ActiveTripRecord(
            id: domain.id.rawValue,
            tripPlanID: domain.tripPlanID.rawValue,
            schemaVersion: currentSchemaVersion,
            payload: try encode(domain)
        )
    }

    func update(from domain: ActiveTrip) throws {
        tripPlanID = domain.tripPlanID.rawValue
        schemaVersion = Self.currentSchemaVersion
        payload = try Self.encode(domain)
    }

    func toDomain() throws -> ActiveTrip {
        guard schemaVersion == Self.currentSchemaVersion else {
            throw PersistenceError.unknownSchemaVersion(schemaVersion)
        }
        let decoded: ActiveTrip
        do {
            decoded = try JSONDecoder().decode(ActiveTrip.self, from: payload)
        } catch {
            throw PersistenceError.decodingFailed("ActiveTrip: \(error)")
        }
        // A Codex review found this record type decoded and returned
        // `payload` unconditionally, even if it disagreed with the `id`/
        // `tripPlanID` columns used to select it (e.g. `fetchActiveTrip
        // (forPlan:)` matching on `tripPlanID` while the payload's own
        // `tripPlanID` silently pointed elsewhere) — a malformed or
        // partially-corrupted record would be returned under the wrong
        // identity instead of failing loudly.
        guard decoded.id.rawValue == id, decoded.tripPlanID.rawValue == tripPlanID else {
            throw PersistenceError.invalidRecord(
                "ActiveTripRecord payload identity (\(decoded.id.rawValue), \(decoded.tripPlanID.rawValue)) does not match record columns (\(id), \(tripPlanID))"
            )
        }
        return decoded
    }

    private static func encode(_ domain: ActiveTrip) throws -> Data {
        do {
            return try JSONEncoder().encode(domain)
        } catch {
            throw PersistenceError.encodingFailed("ActiveTrip: \(error)")
        }
    }
}
