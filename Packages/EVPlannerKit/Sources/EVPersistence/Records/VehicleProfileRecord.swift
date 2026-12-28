import EVCore
import EVDomain
import Foundation
import SwiftData

/// `SyncedStore` record for `VehicleProfile` (`04-PERSISTENCE-AND-SYNC.md`).
/// `VehicleProfile` nests nothing SwiftData's `@Model` macro can represent
/// natively as attributes (`ChargingCurve.Segment`, `EnergyModel`'s curves are
/// plain structs, not enums-with-associated-values, but SwiftData still has
/// no native column mapping for arbitrary nested `Codable` structs) — the
/// whole domain value is encoded directly into `payload`, since nothing here
/// needs independent SwiftData-level querying beyond `id`/`name`.
@Model
public final class VehicleProfileRecord {
    public var id: UUID = UUID()
    public var name: String = ""
    public var schemaVersion: Int = VehicleProfileRecord.currentSchemaVersion
    @Attribute(.externalStorage) public var payload: Data = Data()

    public init(id: UUID, name: String, schemaVersion: Int, payload: Data) {
        self.id = id
        self.name = name
        self.schemaVersion = schemaVersion
        self.payload = payload
    }
}

extension VehicleProfileRecord {
    static let currentSchemaVersion = 1

    static func makeRecord(from domain: VehicleProfile) throws -> VehicleProfileRecord {
        VehicleProfileRecord(
            id: domain.id.rawValue,
            name: domain.name,
            schemaVersion: currentSchemaVersion,
            payload: try encode(domain)
        )
    }

    func update(from domain: VehicleProfile) throws {
        name = domain.name
        schemaVersion = Self.currentSchemaVersion
        payload = try Self.encode(domain)
    }

    func toDomain() throws -> VehicleProfile {
        guard schemaVersion == Self.currentSchemaVersion else {
            throw PersistenceError.unknownSchemaVersion(schemaVersion)
        }
        let decoded: VehicleProfile
        do {
            decoded = try JSONDecoder().decode(VehicleProfile.self, from: payload)
        } catch {
            throw PersistenceError.decodingFailed("VehicleProfile: \(error)")
        }
        // A Codex review found this returned the payload's identity/name
        // unconditionally, hiding a record whose `id`/`name` columns had
        // diverged from its own payload (corruption, or an independent
        // column edit) instead of failing loudly.
        guard decoded.id.rawValue == id, decoded.name == name else {
            throw PersistenceError.invalidRecord(
                "VehicleProfileRecord payload identity (\(decoded.id.rawValue), \(decoded.name)) does not match record columns (\(id), \(name))"
            )
        }
        return decoded
    }

    private static func encode(_ domain: VehicleProfile) throws -> Data {
        do {
            return try JSONEncoder().encode(domain)
        } catch {
            throw PersistenceError.encodingFailed("VehicleProfile: \(error)")
        }
    }
}
