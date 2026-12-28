import EVCore
import EVDomain
import Foundation
import SwiftData

/// `SyncedStore` record for the single `UserPreferences` aggregate
/// (`04-PERSISTENCE-AND-SYNC.md`). Unlike every other record in this
/// directory, there is exactly one row: `id` is always `Self.singletonID`,
/// never a per-aggregate identity, since `UserPreferences` itself has no id.
///
/// `id` is deliberately **not** `@Attribute(.unique)` — no entity in this
/// schema may declare a uniqueness constraint (ADR-0005, CloudKit does not
/// support them; enforced by `CloudKitSchemaLintTests
/// .noEntityDeclaresAUniquenessConstraint()`). That means nothing at the
/// storage layer stops two devices, each offline, from independently
/// inserting their own row with `id == singletonID` before either has seen
/// the other; CloudKit identifies records by their own internal
/// `recordName`, not by this `id` field, so a merge would leave both rows
/// present locally, not silently unify them. `updatedAt` plus
/// `PersistenceStore`'s `reconcileDuplicates(_:)` is this record's answer:
/// on every read or write, if more than one row claims the singleton
/// identity, only the most recently updated one is kept and the rest are
/// deleted — deterministic self-healing on next access, not a merge that
/// depends on `FetchDescriptor`'s unspecified result ordering.
@Model
public final class UserPreferencesRecord {
    public var id: UUID = UUID()
    public var schemaVersion: Int = UserPreferencesRecord.currentSchemaVersion
    @Attribute(.externalStorage) public var payload: Data = Data()
    public var updatedAt: Date = Date.distantPast

    public init(id: UUID, schemaVersion: Int, payload: Data, updatedAt: Date) {
        self.id = id
        self.schemaVersion = schemaVersion
        self.payload = payload
        self.updatedAt = updatedAt
    }
}

extension UserPreferencesRecord {
    static let currentSchemaVersion = 1

    /// A fixed, well-known identity for the one row this record type ever
    /// has — there is no per-user aggregate id to derive it from.
    static let singletonID = UUID(uuidString: "00000000-0000-0000-0000-00005EEDBEEF")!

    static func makeRecord(from domain: UserPreferences) throws -> UserPreferencesRecord {
        UserPreferencesRecord(id: singletonID, schemaVersion: currentSchemaVersion, payload: try encode(domain), updatedAt: Date())
    }

    func update(from domain: UserPreferences) throws {
        schemaVersion = Self.currentSchemaVersion
        payload = try Self.encode(domain)
        updatedAt = Date()
    }

    func toDomain() throws -> UserPreferences {
        guard schemaVersion == Self.currentSchemaVersion else {
            throw PersistenceError.unknownSchemaVersion(schemaVersion)
        }
        do {
            return try JSONDecoder().decode(UserPreferences.self, from: payload)
        } catch {
            throw PersistenceError.decodingFailed("UserPreferences: \(error)")
        }
    }

    private static func encode(_ domain: UserPreferences) throws -> Data {
        do {
            return try JSONEncoder().encode(domain)
        } catch {
            throw PersistenceError.encodingFailed("UserPreferences: \(error)")
        }
    }
}
