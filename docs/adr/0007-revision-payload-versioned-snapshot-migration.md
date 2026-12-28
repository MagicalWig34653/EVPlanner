# ADR-0007: Revision Payload as a Versioned Snapshot (Migration Strategy)

Status: Accepted

## Context

`CLAUDE.md` Definition of Done requires "Persistence migration impact is
addressed" for every slice. `TripPlanRevision` contains a large, evolving nested
shape (route geometry, per-segment energy estimates, charging stops, cost estimate,
explanation) that will change frequently as the planning pipeline
(`docs/Architecture/05-PLANNING-PIPELINE.md`) gains stages and richer output over
Slices 4–12. SwiftData's `VersionedSchema`/`SchemaMigrationPlan` migration mechanism
is designed for column-level schema changes and becomes heavyweight when applied to
every change in a large nested structure that has no independent query need for most
of its fields.

## Decision

`TripPlanRevisionRecord` stores only genuinely queryable columns as SwiftData
attributes (`id`, `planID`, `revisionNumber`, `parentRevisionID`, `createdAt`,
`reason`, `schemaVersion`). The full route/charging/cost/explanation content is
encoded as `Codable` and stored in a single `@Attribute(.externalStorage) var
payload: Data` field. Decoding dispatches on `schemaVersion` to the matching
`Codable` payload type for that version, with an explicit `migrated()` step forward
to the current in-memory type when an old version is read.

## Consequences

- Positive: SwiftData's own migration surface (`04-PERSISTENCE-AND-SYNC.md`) stays
  small and stable — most content changes never touch it, because they change the
  payload's `Codable` shape, not a SwiftData attribute.
- Positive: forward-compatibility is explicit and testable: a fixture-based test can
  load a `schemaVersion: 1` payload and assert it decodes and migrates correctly
  even after the current version has moved to 3 or 4, without a live `ModelContainer`
  migration run.
- Positive: `.externalStorage` keeps large payloads out of the main SwiftData row
  storage, which matters given route geometry and per-segment data can be
  non-trivial in size.
- Negative: the payload's internal fields are not independently queryable by
  SwiftData predicates — a query like "all revisions with cost above X" would
  require either decoding payloads in application code or promoting that field to a
  real column later. Accepted: no current requirement needs querying inside
  revision content; `revisionNumber`/`createdAt`/`reason`/`planID` (the actual query
  needs — "revisions for this plan," "most recent revision") are already real
  columns.
- Negative: a genuine SwiftData-level migration (e.g. adding a new *queryable*
  column) still requires a real `SchemaMigrationPlan` when it happens — this ADR
  narrows how often that's needed but doesn't eliminate the mechanism.

## Alternatives considered

- **Full `VersionedSchema`/`SchemaMigrationPlan` migration for every content
  change.** Rejected as disproportionate: the planning pipeline's output shape is
  expected to change frequently through Slices 4–12, and each change would require
  a formal SwiftData migration stage even though nothing about the *queryable*
  columns changed.
- **Store the full revision as loose SwiftData relationships (one row per route
  segment, per charging stop, etc.).** Rejected: revisions are immutable and always
  read/written as a whole (`ADR-0006`), so relational decomposition buys query
  flexibility that isn't needed and costs significant mapping complexity and
  migration surface for no benefit.
