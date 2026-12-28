# ADR-0004: Domain Value Types Separate from SwiftData Records

Status: Accepted

## Context

`EVDomain` must not import SwiftData (`CLAUDE.md`, `docs/Architecture/02-DEPENDENCY-RULES.md`).
SwiftData's `@Model` macro produces reference types with framework-specific
relationship and query semantics. `TripPlan`, `TripPlanRevision`, `ActiveTrip`, and
`TripCheckpoint` need to be both persistable (via SwiftData) and freely usable as
`Sendable` values passed across `EVApplication` use cases and into Swift Concurrency
tasks without data-race risk.

## Decision

`EVDomain` defines these as plain `Sendable`/`Codable` value types (structs/enums).
`EVPersistence` defines parallel `@Model` record types (`TripPlanRecord`,
`TripPlanRevisionRecord`, etc.) plus bidirectional mappers
(`Record.toDomain()`, `Record.update(from: DomainType)`). No other module sees the
record types; ports in `EVApplication` (`TripPlanRepository`, etc.) accept and
return only domain value types.

## Consequences

- Positive: `EVDomain` and `EVApplication` unit tests never construct a
  `ModelContainer` — they run as plain `swift test` in milliseconds, which is the
  basis of the fast test loop in `docs/Architecture/07-TESTING-STRATEGY.md`.
- Positive: SwiftData schema evolution (new `@Attribute`, changed relationship
  cascade rule) is contained to `EVPersistence`'s record types and mappers; it never
  forces a signature change on a use case.
- Positive: domain value types are trivially `Sendable`, satisfying Swift 6 strict
  concurrency (ADR-0003) without wrapping persistence-framework reference types in
  actors just to pass them between tasks.
- Negative: mapping code exists and must be kept in sync by hand when a domain
  type's shape changes. Mitigated by roundtrip persistence tests
  (`docs/Architecture/07-TESTING-STRATEGY.md`) that fail loudly if a mapper drops a
  field.
- Negative: two type declarations exist for conceptually one thing. Accepted as the
  standard cost of a ports-and-adapters boundary; the alternative (letting SwiftData
  types leak into the domain) was already ruled out by `CLAUDE.md`'s import
  restriction, so this isn't a discretionary tradeoff.

## Alternatives considered

- **Make `EVDomain` types themselves `@Model`.** Rejected outright: violates
  `CLAUDE.md`'s "Domain layer must not import ... SwiftData" directly.
- **Use `Codable` structs as the SwiftData storage representation directly (no
  separate `@Model` records), persisting via manual file-based JSON instead of
  SwiftData.** Considered, but SwiftData was the architect's mandated comparison
  target for local-first persistence (`docs/engineering/DATA_SYNC_AND_PERSISTENCE.md`)
  and provides the querying, migration, and future-CloudKit integration that a
  hand-rolled JSON store would have to reimplement. See ADR-0005 for the
  SwiftData-vs-manual-CloudKit comparison itself.
