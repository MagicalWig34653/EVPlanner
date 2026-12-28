# ADR-0001: Module Layering in a Single Local Swift Package

Status: Accepted

## Context

`CLAUDE.md` requires that the domain layer never import SwiftUI, UIKit, CarPlay,
MapKit UI types, or provider SDKs, and that domain/application logic be shared
across iPhone, iPad, and macOS. A single app target with folder conventions cannot
enforce that boundary at build time — only a compiler error can. We need module
boundaries that are cheap to introduce now (project has no paid Developer Program
membership, no CI yet, small team) but that scale to the full module list in
`docs/Architecture/01-MODULES.md` without a restructuring project later.

## Decision

Use one local Swift package, `Packages/EVPlannerKit`, with one `Package.swift`
declaring multiple library targets (`EVCore`, `EVDomain`, `EVApplication`,
`EVPersistence`, `EVMapKitAdapters`, `EVChargingAPIClient`, `EVDesignSystem`, one
target per feature module, `EVAppComposition`). The Xcode app target depends only on
`EVAppComposition`. Target dependencies encode the allowed-import matrix in
`docs/Architecture/02-DEPENDENCY-RULES.md`.

## Consequences

- Positive: one build graph, one version to think about, no cross-package semver to
  manage while the app has a single consumer (itself). Adding a target is a
  `Package.swift` edit, not a new repository or workspace reference.
- Positive: `swift test` runs `EVCore` through `EVChargingAPIClient` tests in
  seconds without a simulator, enabling the fast domain-test loop central to
  `docs/Architecture/07-TESTING-STRATEGY.md`.
- Negative: all targets share one Swift tools version and one set of package-level
  build settings; a target needing a genuinely different toolchain configuration
  would need to move to its own package. Not expected to matter at this app's size.
- Negative: because it's one package, nothing prevents a *new* target from
  declaring a dependency that violates the intended layering except discipline plus
  the CI check in ADR-0001's sibling enforcement (import-lint in
  `docs/Architecture/02-DEPENDENCY-RULES.md`) — SPM stops illegal *imports*
  structurally, but an engineer could still add an illegal *target dependency* by
  editing `Package.swift`. Mitigated by code review and by the fact that
  `EVAppComposition` being the only "sees everything" module makes such an edit
  visible in diff review.

## Alternatives considered

- **One SPM package per layer** (e.g. `evplanner-core`, `evplanner-domain`, ... as
  separate git repositories or separate local packages with independent
  versioning). Rejected: over-engineered for a single-consumer app pre-1.0; would
  require version-bump ceremony for every cross-cutting domain change, which is
  most changes at this stage.
- **Single app target, no packages, folder-based convention + code review only.**
  Rejected outright: does not satisfy `CLAUDE.md`'s import restriction as anything
  more than a convention; a single accidental `import MapKit` in a domain file would
  compile silently.
