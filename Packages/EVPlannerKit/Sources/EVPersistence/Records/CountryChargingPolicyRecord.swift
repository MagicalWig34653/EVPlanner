import EVCore
import EVDomain
import Foundation
import SwiftData

/// `SyncedStore` record for `CountryChargingPolicy`
/// (`04-PERSISTENCE-AND-SYNC.md`). The whole nested domain value is stored as
/// a versioned JSON payload; only its identity needs SwiftData querying.
@Model
public final class CountryChargingPolicyRecord {
    public var id: UUID = UUID()
    public var schemaVersion: Int = CountryChargingPolicyRecord.currentSchemaVersion
    @Attribute(.externalStorage) public var payload: Data = Data()

    public init(id: UUID, schemaVersion: Int, payload: Data) {
        self.id = id
        self.schemaVersion = schemaVersion
        self.payload = payload
    }
}

extension CountryChargingPolicyRecord {
    static let currentSchemaVersion = 1

    static func makeRecord(from domain: CountryChargingPolicy) throws -> CountryChargingPolicyRecord {
        CountryChargingPolicyRecord(id: domain.id.rawValue, schemaVersion: currentSchemaVersion, payload: try encode(domain))
    }

    func update(from domain: CountryChargingPolicy) throws {
        schemaVersion = Self.currentSchemaVersion
        payload = try Self.encode(domain)
    }

    func toDomain() throws -> CountryChargingPolicy {
        guard schemaVersion == Self.currentSchemaVersion else {
            throw PersistenceError.unknownSchemaVersion(schemaVersion)
        }
        let decoded: CountryChargingPolicy
        do {
            decoded = try JSONDecoder().decode(CountryChargingPolicy.self, from: payload)
        } catch {
            throw PersistenceError.decodingFailed("CountryChargingPolicy: \(error)")
        }
        guard decoded.id.rawValue == id else {
            throw PersistenceError.invalidRecord("CountryChargingPolicyRecord payload identity \(decoded.id.rawValue) does not match record column \(id)")
        }
        return decoded
    }

    private static func encode(_ domain: CountryChargingPolicy) throws -> Data {
        do {
            return try JSONEncoder().encode(domain)
        } catch {
            throw PersistenceError.encodingFailed("CountryChargingPolicy: \(error)")
        }
    }
}
