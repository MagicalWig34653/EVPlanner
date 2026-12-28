# Testing Strategy

Status: Accepted (ADR-0017) · Source requirement: `docs/engineering/ENGINEERING_BRIEF.md`
§"Testing strategy required" · `CLAUDE.md` Definition of Done items 2, 3, 8, 9.

## Test types by module

Slice 4 uses three explicit tiers:

- **Tier A — pure unit tests:** `EVCoreTests`, `EVDomainTests`, and
  `EVApplicationTests`. These cover geo math/polyline splitting, route
  segmentation and confidence-note composition, charging value shapes, and
  `PlanTripUseCase` against fake ports/repositories.
- **Tier B — deterministic adapter/persistence contract tests:**
  `EVMapKitAdaptersTests`, `EVChargingAPIClientTests`, and
  `EVPersistenceTests`. Route-source DTO fixtures, fake HTTP/clock/secret
  providers, representative GoingElectric payloads, and in-memory SwiftData
  make these network-free and repeatable.
- **Tier C — live smoke tests:** real MapKit and GoingElectric requests outside
  ordinary CI. These were **not implemented in Slice 4** and remain a deferred
  follow-up; Tier A/B coverage must not be described as proving live-provider
  availability or credentials.


| Module | Test type | Runner | Notes |
|---|---|---|---|
| `EVCore` | Unit | `swift test` | Unit conversions, id equality, Clock fakes |
| `EVDomain` | Unit + property-based | `swift test` | Energy math, state machines, optimizer — see below |
| `EVApplication` | Unit (use cases against fake ports) | `swift test` | No SwiftData, no MapKit, no network |
| `EVPersistence` | Integration | `swift test` (in-memory `ModelContainer`) | Roundtrip, restoration, CloudKit-rule lint |
| `EVMapKitAdapters` | Adapter contract | `swift test` + manual simulator spot-check | MapKit calls are not mockable at the framework boundary; contract tests assert the *port* mapping logic against captured fixture responses |
| `EVChargingAPIClient` | Adapter contract | `swift test` against golden fixtures | Never hits the real GoingElectric API in CI (ADR-0019) |
| Feature modules | Snapshot/preview + UI | Xcode previews, `XCUITest` | Per `DESIGN_QUALITY.md` visual quality gates |
| `EVAppComposition` | Smoke | `xcodebuild test` | Wiring compiles and resolves; no business-logic assertions belong here |

Package tests (`EVCore` through `EVChargingAPIClient`) run via `swift test` in
seconds, without a simulator. `xcodebuild test` is reserved for what genuinely needs
a simulator/device: UI tests, previews, and the app-target smoke test. This split is
why Slice 1 (pure `EVDomain` energy math) is recommended first — it has zero
simulator dependency and proves the fast test loop works before anything else is
built on top of it.

## Domain math: golden fixtures + property-based tests

Two complementary techniques for `SegmentEnergyEstimator`, `ChargingCurve`
integration, and `ReachabilityEnvelopeCalculator`:

- **Golden fixtures** — hand-computed or externally cross-checked
  input/output pairs for two reference vehicles (a short-range/low-power example and
  a long-range/high-power example), covering ordinary driving. These catch
  regressions in the exact numbers.
- **Property-based tests** — invariants that must hold across *generated* inputs,
  independent of the exact formula:
  - Energy consumed is monotonically non-decreasing in distance for fixed speed.
  - Consumption never yields negative SoC without the estimator reporting
    infeasibility explicitly (never a silently wrapped/clamped value).
  - Charging duration is monotonically non-increasing in station power, for fixed
    SoC window.
  - Recuperation is capped at the vehicle's regen limit regardless of grade steepness.

## Slice 4 adapter, provider, and cache coverage

The implemented Tier B matrix has this shape:

- MapKit DTO-to-domain mapping, error classification, geometry conversion,
  single-leg alternates, multi-leg waypoint stitching, sequential-call failure,
  and cancellation propagation through a fake `RouteSource`.
- GoingElectric request query construction (including API key, rounded radius,
  and supported plug names), decoding/mapping of representative responses,
  protocol-relative detail links, provider field gaps, typed failures, and the
  safe 401/403 `.credentialRejected` default.
- Cache policy with a fake clock, including the exact 24-hour boundary, plus
  SwiftData round-trip/upsert, radius filtering, expired-row exclusion/deletion,
  full deletion, payload identity validation, and `LocalStore` placement.
- Secret hygiene checks cover the checked-in template and git-ignore rule. They
  do not prove runtime Info.plist injection; that mechanism is still unresolved.

UI source-attribution and age-disclosure coverage is implemented in Slice 6. A
confirmed credential-revocation signature remains unavailable. Tier C live-provider
smoke tests remain explicitly deferred.

## Slice 5 design-system, place-search, and planning coverage

The implemented Slice 5 matrix has this shape:

- `EVDesignSystemTests` contains locale-specific formatter goldens and asserts that
  the shared accessibility-identifier raw values are unique.
- `EVApplicationTests` covers `SearchPlacesUseCase` query normalization/empty-input
  behavior and `SeedDefaultVehicleProfilesUseCase`'s empty-store, existing-store,
  and failure paths.
- `EVMapKitAdaptersTests` covers place-search DTO-to-domain mapping, the MapKit and
  transport error table, validation, limits, and cancellation propagation through
  a fake `PlaceSearchSource`.
- `EVFeaturePlanningTests` covers the `PlanningCanvasModel` state machine,
  cancellation/stale-result behavior, route-preview projection, and typed error
  mapping.

Visual coverage is only the deterministic `#Preview` matrix for empty, routing,
loaded, and error states in light/dark appearance and accessibility Dynamic Type.
It is verified visually, never by automated snapshot comparison. In particular,
`check-imports.sh` rejects external target dependencies, so no snapshot-testing
package is available to the feature test target.

## Slice 7 corridor, dedup, and constraint-filter coverage

The implemented Slice 7 matrix has this shape:

- Corridor tiling fixtures cover empty and single-point polylines, ordered
  overlapping splits, span limits, and invalid configuration.
- Identity fixtures cover same-source collapse, proximity agreement merges, and
  phantom-charger disagreement downgrades without silently discarding records.
- Constraint-filter tests exercise pass/fail behavior for connector compatibility,
  access, opening hours, minimum power, global exclusions, and the deliberately
  inert country-scoped exclusion path.
- GoingElectric corridor contracts cover empty queries, bbox parameters, sequential
  tile order, short/full-page pagination, the 10-page safety cap, and cross-tile
  upstream-observation deduplication.

## State-machine transition tests

Every transition and every *forbidden* transition listed in `03-DOMAIN-MODEL.md`
(`TripPlan.status`, `ActiveTrip.state`) has an explicit test — allowed transitions
assert the resulting state and the checkpoint written; forbidden transitions assert
a thrown/typed error, never a silent no-op.

## Persistence restoration tests

For each of the four aggregates: save → simulate process termination (fresh
`ModelContainer` pointed at the same store) → load → assert full field equality
against the pre-save value. This is the mechanical proof behind the "App
termination" and "Resume after charging" acceptance scenarios. CloudKit-compatibility
is checked by a lint test asserting no `@Attribute(.unique)`, all relationships
optional, all properties defaulted (parses the compiled schema via SwiftData's
reflection, not by re-reading source).

## Route-replan and traffic scenario tests

Fixture-driven: a base plan plus an injected traffic delta (via a fake
`DirectionsPort`) exercises `TrafficReevaluationPolicy` across the threshold
boundary conditions from `05-PLANNING-PIPELINE.md` — just-under-threshold (no
replan), just-over-threshold (replan), feasibility-violated (replan regardless of
ETA delta). A repeated small delta must not cause repeated replans ("no flattern" /
no flapping).

## Multi-device sync/conflict simulation tests

Run against `SimulatedMultiDeviceSyncService` (`04-PERSISTENCE-AND-SYNC.md`) before
CloudKit exists: two simulated devices edit the same `TripPlan` concurrently,
assert (a) both resulting revisions are preserved, (b) `headRevisionID` resolves
deterministically, (c) an `ActiveTrip` bound to the pre-edit revision receives
`pendingRevisionID` rather than being silently repointed.

## Currency, tariff validity, and fee calculation tests

`EffectivePriceResolver` and `TripCostCalculator`: tariff outside its `validity`
window is ignored; tariff `priority` ordering; currency mismatch between a tariff
and a station's `PriceObservation` is surfaced as an explicit conversion-or-reject
decision (no silent unit confusion); incomplete inputs produce a `range`, never a
fabricated point value.

## Country-border provider-rule tests

Two stations on opposite sides of a fixture border, each resolving to a different
`CountryChargingPolicy`, asserting the applied policy is named in that station's
`PlanExplanation.Fact` — directly testing the "Country provider rules" acceptance
scenario.

## Amenity radius and opening-hours tests

`AmenityRanker`: amenity beyond `maxWalkingDistance` excluded from scoring;
`requireOpenAtArrival` against an estimated arrival time crossing a closing time;
`.required` necessity excluding a station outright vs. `.preferred` only affecting
rank.

## Structured AI intent validation tests

Deferred until Phase 7 (`docs/engineering/AI_AND_MCP_FUTURE.md`) begins — placeholder
noted here so the test matrix is visible from day one, not designed later.

## UI tests

Critical trip creation/resume flows via `XCUITest`, with accessibility identifiers
from `EVDesignSystem` as stable selectors (never string-matching visible text, which
breaks under localization). macOS-specific: menu command tests, keyboard-shortcut
tests, pointer/hover interaction tests, multiwindow tests — required because
`DESIGN_QUALITY.md` treats macOS as a first-class workstation, not a scaled-up iPad.

## Fault injection

A dedicated fixture-driven suite covering: no network, an expired local
GoingElectric cache entry served past its 24h TTL by mistake (should never
happen — this test exists to catch a regression, not to document expected
behavior), provider timeout, coordinate mismatch (station geometry off the
actual road/site), station
removed mid-navigation, GPS location jump (teleport-sized jump between consecutive
`LocationPort` updates, which must not trigger a spurious replan or a nonsensical
distance-remaining calculation).

## Future: CarPlay and Foundation Models

CarPlay Simulator/manual test matrix and Foundation Models structured-output
validation are explicitly out of scope until their respective slices begin
(`08-IMPLEMENTATION-SLICES.md`, ADR-0015, ADR-0016) — listed here only so the gap is
visible, not to pre-specify tests for code that doesn't exist yet.
