# ADR-0017: Testing Topology and Quality Gates

Status: Accepted

## Context

`docs/engineering/ENGINEERING_BRIEF.md` lists thirteen required testing
disciplines (pure Swift unit tests, property-based tests, golden fixtures,
state-machine tests, persistence restoration tests, replan/traffic scenario tests,
multi-device sync simulation, tariff/fee tests, country-border tests, amenity
tests, AI intent validation, UI tests, macOS interaction tests) plus fault
injection. `CLAUDE.md` requires warnings-as-errors in CI and `xcodebuild` as the
authoritative build/test environment, while also wanting a fast iteration loop —
which `xcodebuild test` alone does not provide for pure domain logic (simulator
boot time dominates for small, frequent test runs).

## Decision

Split the test topology by what a test actually needs, per
`docs/Architecture/07-TESTING-STRATEGY.md`: package-level `swift test` for
`EVCore`/`EVDomain`/`EVApplication`/`EVPersistence` (in-memory `ModelContainer`)/
`EVMapKitAdapters` (mapping logic only)/`EVChargingAPIClient` — no simulator
required, seconds not minutes. `xcodebuild test` reserved for UI tests, SwiftUI
previews/snapshots, and one app-target smoke test verifying `EVAppComposition`
wiring resolves. `scripts/verify.sh` runs both, and `SWIFT_TREAT_WARNINGS_AS_ERRORS
= YES` applies to both from Slice 0.

## Consequences

- Positive: the large majority of the test suite (all of `EVCore` through
  `EVChargingAPIClient`) runs without simulator boot overhead, keeping the
  test-driven-development loop required for domain and pipeline work fast enough to
  actually use continuously.
- Positive: every one of the thirteen required disciplines has a named home in
  `docs/Architecture/07-TESTING-STRATEGY.md`, so no category is silently dropped as
  slices are implemented — that document is the checklist referenced by plan §10.
- Positive: warnings-as-errors from Slice 0 means a warning is caught the moment
  it's introduced, not accumulated silently until a later "clean up warnings" pass
  that never happens.
- Negative: two distinct test-running mechanisms (`swift test` vs. `xcodebuild
  test`) must both be part of CI/`verify.sh`, and a developer must know which one
  a given test belongs to. Mitigated by the module-to-test-type table in
  `07-TESTING-STRATEGY.md` being unambiguous (it's determined by which module the
  code under test lives in, not a judgment call).
- Negative: adapter contract tests for `EVMapKitAdapters` cannot fully exercise real
  MapKit network behavior in the fast package-test loop; a residual gap is covered
  only by manual simulator spot-checks (also noted in ADR-0008).

## Alternatives considered

- **Run everything through `xcodebuild test` uniformly.** Rejected: would make the
  domain/pipeline test-driven-development loop (hundreds of energy-math and
  optimizer test cases expected through Slices 1–11) slow enough to discourage
  running tests continuously, undermining the TDD workflow `CLAUDE.md`'s workflow
  section implies ("Run formatting, build, and tests" as a standard step).
- **Skip package-level tests entirely, rely only on `xcodebuild test`.** Rejected
  for the same reason, more severely — would also lose the ability to run domain
  tests without a simulator/device available at all, which matters for CI cost and
  speed.
