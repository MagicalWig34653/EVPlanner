# Data Sync and Persistence

## Decision target
Use a local-first repository. The architect must produce an ADR comparing SwiftData with manual CloudKit synchronization and select a migration-safe approach.

## Required model separation
- `TripPlan`: editable plan.
- `TripPlanRevision`: immutable snapshot used for audit/conflict handling.
- `ActiveTrip`: navigation session based on one revision.
- `TripCheckpoint`: resumable progress state.
- `SyncMetadata`: record identity, revision/vector metadata, timestamps and tombstone state.

## Storage policy
Synchronize: plans, revisions, vehicles, preferences, country provider rules, personal tariffs, favorites and reduced active-trip checkpoints.
Local only: map/routing caches, raw provider payloads, detailed location history, diagnostics and ephemeral search results.

## Conflict rules
- Never overwrite an active trip automatically.
- Preserve both versions when safe automatic merge is impossible.
- Ordered waypoint edits and tariff edits require explicit merge policies.
- Deletion uses tombstones until all known devices can observe it.
- Sync failures never block local save or navigation.

## Capability staging
Before paid membership/cloud capability: local persistence plus file export/import and simulated sync tests.
After capability availability: private CloudKit database, multi-device conflict tests and production schema deployment.
