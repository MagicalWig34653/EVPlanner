import EVCore
import EVDomain
import Foundation
import SwiftData

/// `SyncedStore` record for `PersonalTariff` (`04-PERSISTENCE-AND-SYNC.md`).
/// The whole nested domain value is stored as a versioned JSON payload;
/// only its identity needs independent SwiftData querying.
@Model
public final class PersonalTariffRecord {
    public var id: UUID = UUID()
    public var schemaVersion: Int = PersonalTariffRecord.currentSchemaVersion
    @Attribute(.externalStorage) public var payload: Data = Data()

    public init(id: UUID, schemaVersion: Int, payload: Data) {
        self.id = id
        self.schemaVersion = schemaVersion
        self.payload = payload
    }
}

extension PersonalTariffRecord {
    static let currentSchemaVersion = 1

    static func makeRecord(from domain: PersonalTariff) throws -> PersonalTariffRecord {
        PersonalTariffRecord(id: domain.id.rawValue, schemaVersion: currentSchemaVersion, payload: try encode(domain))
    }

    func update(from domain: PersonalTariff) throws {
        schemaVersion = Self.currentSchemaVersion
        payload = try Self.encode(domain)
    }

    func toDomain() throws -> PersonalTariff {
        guard schemaVersion == Self.currentSchemaVersion else {
            throw PersistenceError.unknownSchemaVersion(schemaVersion)
        }
        let decoded: PersonalTariff
        do {
            decoded = try JSONDecoder().decode(PersonalTariff.self, from: payload)
        } catch {
            throw PersistenceError.decodingFailed("PersonalTariff: \(error)")
        }
        guard decoded.id.rawValue == id else {
            throw PersistenceError.invalidRecord("PersonalTariffRecord payload identity \(decoded.id.rawValue) does not match record column \(id)")
        }
        return decoded
    }

    private static func encode(_ domain: PersonalTariff) throws -> Data {
        do {
            return try JSONEncoder().encode(domain)
        } catch {
            throw PersistenceError.encodingFailed("PersonalTariff: \(error)")
        }
    }
}
