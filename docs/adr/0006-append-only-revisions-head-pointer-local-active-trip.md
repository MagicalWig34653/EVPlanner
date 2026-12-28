# ADR-0006: Append-Only Revisions with a Head Pointer; ActiveTrip Stays Local

Status: Accepted

## Context

`docs/product/ACCEPTANCE_SCENARIOS.md` requires: "Given navigation started from
revision 3, when revision 4 is edited on another device, then the active trip is not
silently replaced." `CLAUDE.md` requires "an active trip is never silently
overwritten by sync" and "every replan references the prior plan and records a
reason." SwiftData/CloudKit (ADR-0005) offers only last-write-wins conflict
resolution at the record level — any design relying on fine-grained field merging
inside a mutable record would be unsafe under that constraint.

## Decision

`TripPlanRevision` records are **immutable and append-only**: once created, a
revision is never updated, only superseded by a new revision referencing it via
`parentRevisionID`. `TripPlan.headRevisionID` is the only mutable pointer, updated
when a new revision is accepted as current. `ActiveTrip` is not synchronized at all
— it is device-local, bound to the specific `revisionID` it started from. Remote
changes to `headRevisionID` while an `ActiveTrip` exists set
`ActiveTrip.pendingRevisionID` instead of altering the active trip; only an explicit
user action (`AdoptRemoteRevisionUseCase`) applies the update.

## Consequences

- Positive: last-write-wins conflict resolution becomes provably harmless for
  revision content — two devices can never write conflicting data to the *same*
  revision, because a revision is never written to twice. This directly resolves
  the tension between CloudKit's limited conflict model (ADR-0005) and the "never
  silently overwrite" requirement.
- Positive: "every replan references the prior plan and records a reason"
  (`ENGINEERING_BRIEF.md`) falls out of the data model automatically —
  `parentRevisionID` and `reason` are required fields on every revision, not an
  optional audit log bolted on afterward.
- Positive: keeping `ActiveTrip` local avoids reasoning about CloudKit push latency
  inside a real-time navigation actor, and matches the actual acceptance
  requirement (resume on the *same* device), not a stronger requirement (live
  cross-device progress) the product spec never asked for.
- Negative: revision history grows unboundedly for a plan edited many times.
  Accepted for now; a pruning/archival policy for old superseded revisions is
  deferred until real usage data suggests it's needed, and is a non-breaking
  addition later (old revisions can be archived without touching the head-pointer
  mechanism).
- Negative: cross-device *live* progress visibility (seeing another device's active
  navigation in real time) is not provided by this design. Not a stated
  requirement; `TripCheckpoint` (synced, coarse-grained) gives "resume where another
  device left off" without needing live visibility.

## Alternatives considered

- **Mutable `TripPlan` with field-level CloudKit conflict resolution.** Rejected:
  CloudKit has no field-level merge; this would require significant custom conflict
  UI/logic to avoid silent data loss on concurrent edits, precisely what the
  acceptance scenario prohibits.
- **Synchronize `ActiveTrip` for live multi-device visibility.** Rejected as
  unnecessary scope: not required by any acceptance scenario, and it would
  introduce sync-latency reasoning into the real-time navigation actor
  (`ActiveTripSession`) for no requested benefit.
