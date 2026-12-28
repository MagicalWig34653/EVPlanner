# Persistence and Synchronization

Status: Accepted · Module: `EVPersistence` · Related: ADR-0005, ADR-0006, ADR-0007 ·
Source requirement: `docs/engineering/DATA_SYNC_AND_PERSISTENCE.md`

## Two stores, one container

```swift
let schema = Schema([...syncedModels])
let syncedConfig = ModelConfiguration("Synced", schema: schema, cloudKitDatabase: .automatic)
let localConfig  = ModelConfiguration("Local",  schema: localSchema, cloudKitDatabase: .none)
let container = try ModelContainer(for: schema, localSchema, configurations: [syncedConfig, localConfig])
```

| Store | Records | CloudKit later |
|---|---|---|
| `SyncedStore` | `TripPlanRecord`, `TripPlanRevisionRecord`, `VehicleProfileRecord`, `CountryChargingPolicyRecord`, `PersonalTariffRecord`, `TripCheckpointRecord`, `UserPreferencesRecord` | Yes, private database |
| `LocalStore` | `ActiveTripRecord`, `ChargingStationCacheRecord`; later, when consumed: `RouteGeometryCacheRecord`, `LocationHistoryRecord`, `DiagnosticsRecord` | Never |

No separate `FavoriteRecord` exists: ADR-0018 (Slice 2) settled `isFavorite` as
an orthogonal `Bool` field directly on `TripPlanRecord`, not a distinct
synced aggregate — `DATA_SYNC_AND_PERSISTENCE.md`'s original "Favorite" row
predates that decision and is superseded by it, per this document's own
"corresponds one-to-one" claim below now being read through ADR-0018 rather
than that source doc's literal wording.

`RawProviderPayloadRecord`, named in the original storage inventory, is deliberately
deferred: `ChargingStationCachePort` has no raw-payload consumer, so Slice 4 does
not add unused placeholder schema. If a later use case establishes a retention need,
it must define that record and its lifecycle then. This follows the same deliberate
deferral discipline used for `BoundingBox` and `NavigationProgress` elsewhere.

The table refines the source inventory to implemented records and named future
records. Enforcement is structural: a record type is compiled into exactly one
`Schema`, so a developer cannot accidentally add a synced field to a local-only
record without moving the whole type.

`UserPreferencesRecord` is the one exception to the usual one-record-per-domain-
aggregate-instance shape. `UserPreferences` is a single settings value rather
than a collection, so the record always uses one fixed, well-known UUID and is
updated in place. A missing row means first launch:
`PersistenceStore.fetchPreferences()` returns the real `UserPreferences()`
defaults. It belongs in `SyncedStore` because map and navigation choices are
user-authored personal data, like vehicles and personal tariffs, rather than
device-local runtime or cache state (ADR-0029).

`ActiveTrip` **is** persisted, as `ActiveTripRecord` in `LocalStore` (added
Slice 10) — but it is **not** a synced record: it never appears in
`SyncedStore`'s schema, so it never reaches CloudKit. See "Why ActiveTrip
stays local, and TripCheckpoint is the synced projection" below for why, and
for exactly what that split means for the "atomic" trip-transition write.

## GoingElectric cache — `LocalStore` only, never CloudKit, 24h TTL (ADR-0019)

`ChargingStationCacheRecord` is permanently `LocalStore`-only for GoingElectric
data, not merely placed there by today's default. Its implemented fields are:
`upstreamStationID`, `latitude`, `longitude`, `fetchedAt`, `expiresAt`,
`schemaVersion`, and an external-storage `payload` containing the encoded
`ChargingStation`.

- The record carries `fetchedAt: Date` and `expiresAt: Date`
  (`fetchedAt + 24h`, always — this app's own ceiling, never derived from an
  upstream cache-control hint).
- `PersistenceStore.store` upserts by the first observation's
  `upstreamStationID`; the payload identity must match that column when decoded.
- Reads by upstream ID or radius return only rows where `now < expiresAt`.
  Equality is expired: at `now == expiresAt` the row is never returned.
- **Deletion, not just non-sync:** each record is deleted outright — never
  merely marked stale and left in place — under three triggers, each with the
  guarantee it can actually meet (see `06-API-CONTRACT.md`): past `expiresAt`
  (logically invalidated immediately at
  every read regardless of row state; physically deleted opportunistically at
  next launch/access/background-refresh, since no app can guarantee its own
  execution at an exact future instant while suspended); on logout or
  locally-initiated disablement (synchronous and immediate — both are
  foregrounded user actions); and on detecting a **provider-confirmed**
  credential revocation (synchronous and immediate *upon detection*, and
  scoped to **every** cached row, not just the one involved in the failing
  request — one shared key means a confirmed revocation invalidates the
  entire GoingElectric cache at once). "Provider-confirmed" is deliberate: a
  bare `401`/`403` is not by itself evidence of revocation (`403` commonly
  means a request-specific denial, not a dead credential); the specific
  response GoingElectric uses to signal genuine credential invalidity must be
  confirmed against their real API before implementation, and only
  a response matching that confirmed signature triggers the full-cache wipe.
  Detection itself has no bound, since it requires the app to be online and
  mid-request after an event it has no other way to learn about; this is
  **not** a foregrounded user action and must not be treated as one. "Never
  synced" and "never retained past its lifecycle" are two separate
  guarantees; both are required.
- The CloudKit-compatibility lint test (`07-TESTING-STRATEGY.md`)
  asserts the cache record is declared only
  in the `LocalStore` `Schema`, never `SyncedStore` — a structural regression
  (someone moving the type between schemas) fails a test, not just a review.

## Why domain types and SwiftData records are separate (ADR-0004)

`EVDomain.TripPlan` is a `Sendable` value type with no persistence framework
knowledge. `EVPersistence.TripPlanRecord` is a `@Model` reference type shaped for
SwiftData's relationship/query model. A bidirectional mapper
(`TripPlanRecord.toDomain() -> TripPlan`, `TripPlanRecord.update(from: TripPlan)`)
lives in `EVPersistence` only.

This costs mapping code but buys:
- `EVDomain` and `EVApplication` compile and test with zero SwiftData dependency —
  domain unit tests run in milliseconds with `swift test`, no `ModelContainer` setup.
- SwiftData schema evolution (new `@Attribute`, relationship changes) never forces a
  change to a use case's signature.
- The mapper is the single place that must handle "record fields SwiftData requires
  but the domain doesn't care about" (e.g. CloudKit's mandatory optionality below).

## CloudKit-compatible schema from day one (ADR-0005)

No paid Developer Program membership exists yet (`PLATFORM_STRATEGY.md`), so CloudKit
sync cannot be turned on. The schema is still written to CloudKit's constraints now,
because retrofitting them later is a migration, not a toggle:

- No `@Attribute(.unique)` anywhere (CloudKit has no unique constraints).
- Every relationship is optional; every non-relationship property has a default
  (CloudKit requires this for schema evolution safety).
- No `.deny` delete rule (CloudKit doesn't support it — use `.nullify` or `.cascade`
  deliberately, never rely on delete-time referential errors).
- Identity is always a device-generated `UUID`, never a database-assigned integer.

## Revision payload and migration strategy (ADR-0007)

`TripPlanRevisionRecord` keeps only queryable columns as SwiftData attributes:

```swift
@Model final class TripPlanRevisionRecord {
    var id: UUID
    var planID: UUID
    var revisionNumber: Int
    var parentRevisionID: UUID?
    var createdAt: Date
    var reasonRaw: String
    var schemaVersion: Int
    @Attribute(.externalStorage) var payload: Data   // encoded TripPlanRevisionPayload
}
```

`payload` holds a versioned `Codable` snapshot (route, charging stops, cost
estimate, explanation, frozen constraints). Decoding is `schemaVersion`-dispatched
in `EVPersistence`:

```swift
switch record.schemaVersion {
case 1: try JSONDecoder().decode(TripPlanRevisionPayloadV1.self, from: record.payload).migrated()
case 2: try JSONDecoder().decode(TripPlanRevisionPayloadV2.self, from: record.payload)
default: throw PersistenceError.unknownSchemaVersion(record.schemaVersion)
}
```

This keeps the SwiftData schema surface small and stable — most future changes to
what a revision *contains* (new cost-estimate fields, richer explanations) become a
new payload version and a `migrated()` function, not a `VersionedSchema`/
`SchemaMigrationPlan` SwiftData migration. SwiftData migrations are reserved for
changes to the queryable columns themselves (rare, and reviewed as their own ADR
when they happen).

**GoingElectric content within `payload` (ADR-0019):** wherever the payload
references a GoingElectric-sourced charging stop, it stores only the provider ID
(`ChargingSiteID`/GoingElectric upstream ID) and the plan-relevant fields needed to
render/resume the trip (coordinate, connector, price/availability *at planning
time*) — never a durable full copy of the raw GoingElectric record (that lives
only in the transient, `LocalStore`-only, 24h-TTL cache above, which this
`SyncedStore` payload must never duplicate). Before navigation starts or the plan
is re-edited, `EVApplication` refetches any referenced station whose local cache
entry is missing or expired, using the stored provider ID — a plan is never
navigated against data implicitly assumed fresh past the 24-hour ceiling.

## Why ActiveTrip stays local, and TripCheckpoint is the synced projection

`ActiveTrip` contains a live SwiftUI-observed navigation state and does not need
cross-device visibility mid-drive — the acceptance scenario is "resume on the
*same* device after relaunch," not "see live progress on another device." Making it
synced would also mean reasoning about CloudKit push latency inside an actor that
must react in real time.

Instead, `TripCheckpoint` — reduced, coarse-grained, written at every state
transition — is the synced artifact. A second device that opens the same `TripPlan`
sees the latest checkpoint and can offer "resume from where the other device left
off," without the first device's live `ActiveTrip` ever leaving the device.

`ActiveTripTransitionRecording` (`EVApplication`) is what
`ENGINEERING_BRIEF.md`'s "Persist state transitions atomically" resolves to in
practice: it saves the transitioned `ActiveTrip` first, then the `TripCheckpoint`,
as two explicitly-ordered separate saves — **not** one cross-store atomic
transaction, since `ActiveTripRecord` (`LocalStore`) and `TripCheckpointRecord`
(`SyncedStore`) are two different `ModelConfiguration`s, each backed by its own
on-disk store, and no SwiftData API commits two different configurations as one
indivisible write. Ordering the trip save first means a failure between the two
leaves the same-device resume guarantee above fully intact; only the synced
checkpoint projection would be at most one transition behind, and that failure
still surfaces to the caller rather than being hidden (Codex stop-hook review,
Slice 10, round 2 — an earlier version of this section overclaimed literal
cross-store atomicity).

## Conflict rules

CloudKit provides no custom merge — "last write wins" per record is the only
primitive available. The schema is designed so that's almost always sufficient:

- **`TripPlanRevisionRecord` is append-only.** Two devices can never conflict on the
  same revision because a revision, once created, is never updated. A conflict on
  create (same `revisionNumber` from two devices) is resolved by
  `(revisionNumber, createdByDeviceID)` ordering, and both resulting revisions are
  kept — one is treated as `parentRevisionID`-superseded but neither is deleted
  ("Preserve both versions when safe automatic merge is impossible" — verbatim from
  `DATA_SYNC_AND_PERSISTENCE.md`).
- **The only real conflict surface is `TripPlan.headRevisionID`.** If it changes
  remotely while a local `ActiveTrip` still points at the old revision, that is
  exactly the "Active-trip conflict protection" scenario: `ActiveTrip.pendingRevisionID`
  is set, nothing is silently replaced, and `AdoptRemoteRevisionUseCase` is the only
  path that resolves it — always a user action while a trip is active.
- **Waypoint list edits and tariff edits** are the two fields
  `DATA_SYNC_AND_PERSISTENCE.md` calls out as needing explicit merge policy. Both
  are resolved the same way: an edit to a `TripPlan` (not a revision) always
  produces a new revision rather than mutating history, so "merge" reduces to "which
  revision is now head" — already covered above. There is no field-level merge
  inside a revision because revisions are immutable.
- **Deletion uses tombstones** in `SyncMetadata` (`isDeleted: Bool`,
  `deletedAt: Date?`) until sync confirms all known devices observed it, per
  `DATA_SYNC_AND_PERSISTENCE.md`.
- **Sync failures never block local save.** `TripSyncService` calls happen
  after the local SwiftData save commits, never inside the same transaction.

## TripSyncService staging

`TripSyncService` is a port in `EVApplication`. Three implementations across time,
same interface, so the use cases above never change:

1. **`FileExportSyncService`** (Phase 1+) — provider-neutral JSON export/import,
   satisfies `PRODUCT_SPEC.md`'s "Export/import remains available as a
   provider-neutral fallback" independent of any cloud capability.
2. **`SimulatedMultiDeviceSyncService`** (Phase 1+, test-only) — an in-memory
   fake with deliberately injectable latency/conflict scenarios, used to write the
   "multi-device sync/conflict simulation tests" `ENGINEERING_BRIEF.md` requires
   before CloudKit exists at all.
3. **`CloudKitSyncService`** (Phase 5, after Developer Program capability) — real
   private-database sync. Because the schema was CloudKit-compatible from day one
   and conflict handling was already built against the append-only model, this
   implementation is additive, not a redesign.

## What this document does not cover

The planning pipeline that produces the data being persisted:
`05-PLANNING-PIPELINE.md`. The full field-level shape of each type mentioned here:
`03-DOMAIN-MODEL.md`. Persistence test requirements: `07-TESTING-STRATEGY.md`.
