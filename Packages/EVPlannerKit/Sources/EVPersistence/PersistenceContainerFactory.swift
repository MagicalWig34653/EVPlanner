import Foundation
import SwiftData

/// Builds the two-store `ModelContainer` `04-PERSISTENCE-AND-SYNC.md`
/// specifies: one container, two `ModelConfiguration`s (`SyncedStore` /
/// `LocalStore`), each with its own `Schema` subset.
///
/// `cloudKitDatabase` is `.none` for both configurations for now — no paid
/// Apple Developer Program membership exists yet (`PLATFORM_STRATEGY.md`), so
/// passing `.automatic` today would fail at runtime with no entitlement to
/// back it, not just be premature. The schema itself is already written to
/// CloudKit's constraints (ADR-0005: no `.unique` attributes, every
/// non-relationship property defaulted, device-generated `UUID` identity) so
/// flipping `SyncedStore`'s configuration to `.automatic` later is additive,
/// not a redesign.
public enum PersistenceContainerFactory {
    static let syncedRecordTypes: [any PersistentModel.Type] = [
        VehicleProfileRecord.self,
        TripPlanRecord.self,
        TripPlanRevisionRecord.self,
        TripCheckpointRecord.self,
        PersonalTariffRecord.self,
        CountryChargingPolicyRecord.self,
        UserPreferencesRecord.self,
    ]

    static let localRecordTypes: [any PersistentModel.Type] = [
        ActiveTripRecord.self,
        ChargingStationCacheRecord.self,
    ]

    /// `syncedStoreURL`/`localStoreURL` let a caller pin each store to an
    /// explicit on-disk file — used by `RestoreAfterRestartTests` to open a
    /// **second**, independently-constructed container against the exact
    /// same files a first container wrote to, which is the only way to
    /// actually prove persistence survives process termination rather than
    /// just surviving within one still-open `ModelContainer`. When both are
    /// `nil`, `inMemory` controls whether SwiftData uses its own transient
    /// in-memory store (tests that don't care about real restart) or its
    /// own default on-disk location (production use, via
    /// `EVAppComposition`).
    public static func makeContainer(
        inMemory: Bool = false,
        syncedStoreURL: URL? = nil,
        localStoreURL: URL? = nil
    ) throws -> ModelContainer {
        let syncedSchema = Schema(syncedRecordTypes)
        let localSchema = Schema(localRecordTypes)
        let combinedSchema = Schema(syncedRecordTypes + localRecordTypes)

        let syncedConfiguration: ModelConfiguration = if let syncedStoreURL {
            ModelConfiguration("SyncedStore", schema: syncedSchema, url: syncedStoreURL, cloudKitDatabase: .none)
        } else {
            ModelConfiguration("SyncedStore", schema: syncedSchema, isStoredInMemoryOnly: inMemory, cloudKitDatabase: .none)
        }
        let localConfiguration: ModelConfiguration = if let localStoreURL {
            ModelConfiguration("LocalStore", schema: localSchema, url: localStoreURL, cloudKitDatabase: .none)
        } else {
            ModelConfiguration("LocalStore", schema: localSchema, isStoredInMemoryOnly: inMemory, cloudKitDatabase: .none)
        }

        return try ModelContainer(
            for: combinedSchema,
            configurations: [syncedConfiguration, localConfiguration]
        )
    }
}
