import Foundation
import SwiftData
import Testing
@testable import EVPersistence

/// `07-TESTING-STRATEGY.md`'s CloudKit-compatibility lint, extended per
/// `04-PERSISTENCE-AND-SYNC.md`'s GoingElectric-cache note to also assert
/// store placement for record types that must never be promoted to the wrong
/// schema. Both `ActiveTripRecord` and `ChargingStationCacheRecord` must stay
/// in `LocalStore` and are covered explicitly below.
// `.serialized`: SwiftData/CoreData's underlying stack has observed
// intermittent crashes (SIGSEGV) under this project's default heavy test
// parallelism when many independent in-memory `ModelContainer`s are created
// concurrently across suites in one process (reproduced directly: ~1-in-4
// full `swift test` runs crashed before this trait was added, zero crashes
// in repeated runs after). Serializing every `EVPersistenceTests` suite this
// way is the documented, code-level mitigation rather than reaching for a
// CLI flag or reducing test coverage.
@Suite("CloudKit-compatible schema lint", .serialized)
struct CloudKitSchemaLintTests {
    @Test func noEntityDeclaresAUniquenessConstraint() throws {
        let container = try PersistenceContainerFactory.makeContainer(inMemory: true)
        for entity in container.schema.entities {
            #expect(entity.uniquenessConstraints.isEmpty, "\(entity.name) declares a uniqueness constraint, which CloudKit does not support (ADR-0005)")
        }
    }

    @Test func activeTripRecordIsDeclaredOnlyInTheLocalStoreSchema() {
        let localIDs = Set(PersistenceContainerFactory.localRecordTypes.map(ObjectIdentifier.init))
        let syncedIDs = Set(PersistenceContainerFactory.syncedRecordTypes.map(ObjectIdentifier.init))
        #expect(localIDs.contains(ObjectIdentifier(ActiveTripRecord.self)))
        #expect(!syncedIDs.contains(ObjectIdentifier(ActiveTripRecord.self)))
    }

    @Test func chargingStationCacheRecordIsDeclaredOnlyInTheLocalStoreSchema() {
        let localIDs = Set(PersistenceContainerFactory.localRecordTypes.map(ObjectIdentifier.init))
        let syncedIDs = Set(PersistenceContainerFactory.syncedRecordTypes.map(ObjectIdentifier.init))
        #expect(localIDs.contains(ObjectIdentifier(ChargingStationCacheRecord.self)))
        #expect(!syncedIDs.contains(ObjectIdentifier(ChargingStationCacheRecord.self)))
    }

    @Test func syncedAggregatesAreDeclaredOnlyInTheSyncedStoreSchema() {
        let localIDs = Set(PersistenceContainerFactory.localRecordTypes.map(ObjectIdentifier.init))
        let syncedIDs = Set(PersistenceContainerFactory.syncedRecordTypes.map(ObjectIdentifier.init))
        let expectedSyncedIDs = [
            ObjectIdentifier(VehicleProfileRecord.self),
            ObjectIdentifier(TripPlanRecord.self),
            ObjectIdentifier(TripPlanRevisionRecord.self),
            ObjectIdentifier(TripCheckpointRecord.self),
            ObjectIdentifier(PersonalTariffRecord.self),
            ObjectIdentifier(CountryChargingPolicyRecord.self),
            ObjectIdentifier(UserPreferencesRecord.self),
        ]
        for id in expectedSyncedIDs {
            #expect(syncedIDs.contains(id))
            #expect(!localIDs.contains(id))
        }
    }

    @Test func containerBuildsWithBothConfigurationsPresent() throws {
        // A construction failure here (e.g. a type declared in neither/both
        // schemas) is itself a regression signal — the two checks above
        // assert *which* schema a type is in; this asserts the container as
        // a whole is still buildable at all.
        _ = try PersistenceContainerFactory.makeContainer(inMemory: true)
    }
}
