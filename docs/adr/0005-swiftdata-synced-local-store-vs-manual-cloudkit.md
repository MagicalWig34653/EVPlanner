# ADR-0005: SwiftData with Synced/Local Store Split, Not Manual CloudKit Sync

Status: Accepted

## Context

`docs/engineering/DATA_SYNC_AND_PERSISTENCE.md` explicitly requires "an ADR
comparing SwiftData with manual CloudKit synchronization and select a migration-safe
approach," with a storage policy separating synced data (plans, revisions, vehicles,
preferences, country rules, tariffs, favorites, reduced checkpoints) from local-only
data (map/routing caches, raw provider payloads, location history, diagnostics). No
paid Apple Developer Program membership exists yet, so CloudKit itself cannot be
turned on during Phase 1–4 (`docs/engineering/PLATFORM_STRATEGY.md`).

## Decision

Use SwiftData for both synced and local-only data, in **two separate
`ModelConfiguration`s within one `ModelContainer`**: a `SyncedStore` configured with
`cloudKitDatabase: .automatic` (inert until CloudKit capability exists) and a
`LocalStore` configured with `cloudKitDatabase: .none`. The schema is written to
CloudKit's structural constraints (no unique attributes, optional relationships,
defaulted properties, no `.deny` delete rules) from the first commit, even before
CloudKit is enabled — detailed in `docs/Architecture/04-PERSISTENCE-AND-SYNC.md`.
Manual CloudKit synchronization (hand-rolled `CKRecord` mapping and push/pull logic)
is not built.

## Consequences

- Positive: SwiftData's CloudKit integration, once entitlement exists, is close to a
  configuration change (point `SyncedStore` at a real container) rather than new
  sync-engine code, *because* the schema was already CloudKit-compatible.
- Positive: the store split makes the storage policy in
  `DATA_SYNC_AND_PERSISTENCE.md` a structural property of the schema (a record type
  is compiled into exactly one `Schema`) rather than a convention that could be
  violated by a future careless addition.
- Positive: local development and testing (Phase 1–4, no cloud capability) works
  identically to how it will work with CloudKit enabled — no separate "offline mode"
  code path to maintain and later delete.
- Negative: SwiftData's CloudKit integration provides no custom merge logic — only
  record-level "latest wins." This is why `docs/Architecture/04-PERSISTENCE-AND-SYNC.md`
  designs the append-only-revision model specifically to make that limitation
  harmless (a conflict can only ever occur on the `headRevisionID` pointer, not
  inside historical data).
- Negative: CloudKit-compatible schema constraints (no unique attributes, for
  example) sometimes force application-level uniqueness checks that a database-level
  constraint would have handled for free. Accepted; the checks are cheap use-case-
  layer logic.

## Alternatives considered

- **Manual CloudKit synchronization** (own `CKRecord` mapping, custom conflict
  resolution, push/pull scheduling) with a separate local persistence layer (e.g.
  plain SQLite or file-based JSON). Rejected: significantly more code to write and
  test for sync semantics that SwiftData already provides once the schema is written
  correctly, and it would require *also* building the local persistence layer
  SwiftData already gives for free. The manual approach would only be justified by a
  concrete SwiftData limitation this project hits — none identified.
- **CloudKit from day one, requiring paid membership before any persistence code is
  written.** Rejected by the explicit project constraint in
  `docs/engineering/PLATFORM_STRATEGY.md` — membership does not exist yet, and
  blocking all persistence work on it would stall the entire vertical-slice plan.
