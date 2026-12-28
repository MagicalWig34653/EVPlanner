# Session Progress Log

Purpose: a session-continuity record, not an architecture document. Read this
first when picking up work on EVPlanner in a new session — it captures
decisions and reasoning that a plain `git log` or a fresh read of
`docs/Architecture/` cannot reconstruct on its own (the *what* is in the
commits; the *why*, the review history, and the environment gotchas are
here). `docs/Architecture/08-IMPLEMENTATION-SLICES.md` is the durable slice
plan; this document is the dynamic "where things actually stand" companion
to it. Update this file at the end of every work session on this project.

Last updated: 2026-08-09, after the UI-correction pass against
`docs/ui/UI_VISION.md` was implemented, independently Codex-reviewed, had its
Critical/High (and two cheap Medium/Low) findings fixed, and was fully
re-verified; the implementation and this documentation update are not
committed yet.

**Note for whoever edits this file next:** this document is itself
version-controlled, so it can never truthfully state its own commit hash,
the exact current commit count, or a "this is the full, current `git log`"
snapshot — by the time that edit is committed, the commit that lands it is
already missing from any such list, and the very next commit after that
makes a stated count wrong too. Don't add one back in. Reference specific,
already-landed commits by hash when the fact being described is permanently
true of that commit (e.g. "the architecture docs were added in `423b2a8`"
stays true forever); for "what's the current state of `main`," say so in
words and point at `git log --oneline`, don't try to enumerate or count it
here. This exact mistake was made and caught once already in this file's
own history — see it in `git log -p -- docs/PROGRESS.md` if curious.

## TL;DR

- Full target architecture, 9 architecture docs, and 17 ADRs are committed
  in `docs/Architecture/` and `docs/adr/` (`423b2a8`).
- **Slice 0 (Foundation) is implemented, fully verified, and committed**
  (`aab074d`).
- **Slice 1 (Vehicle & Energy) is implemented, Codex-reviewed, fully
  verified, and committed.** `EVCore` units + `VehicleProfileID`, `EVDomain`
  vehicle/energy value types and the three pure planning-pipeline services
  (`SegmentEnergyEstimator`, `ReachabilityEnvelopeCalculator`,
  `ChargingDurationEstimator`), two golden-fixture reference vehicles, and
  43 package tests (`EVCoreTests`/`EVDomainTests`) — see "Slice 1" below for
  the full detail and the Codex findings that were fixed before committing.
- **Slice 2 (Plan State Machine) is implemented, Codex-reviewed (three
  rounds), fully verified, and committed.** `TripPlan`/`TripPlan.Status` with
  an explicit transition table, `TripPlanRevision` (lineage-validated,
  including through decoding), `PlannerConstraint`, and `ActiveTrip` with a
  full `State`/`PausableState` machine (bounds-validated, including through
  decoding) — see "Slice 2" below for the full detail, the isFavorite
  decision (ADR-0018), and all Codex findings across three review rounds.
  89 package tests pass.
- **The GoingElectric proxy architecture is removed and the direct client is now
  implemented.** ADR-0019 (supersedes
  ADR-0009, voids ADR-0010): the app now calls GoingElectric directly from
  the device, driven by GoingElectric's own current API usage terms — see
  "GoingElectric architecture pivot" below for the full detail, the explicit
  `CLAUDE.md` "no secrets in the app bundle" exception this required, and
  what changed vs. what's still deferred. Slice 4 added the radius client,
  normalization, typed failures, 24h local cache, and provider-neutral
  `Config/Secrets.xcconfig` convention. Slice 6 has since delivered the disclosure
  UI and resolved runtime secret injection; corridor tiling/pagination and live
  smoke tests remain open.
- `CLAUDE.md`'s Workflow section now has an explicit step 8 — commit a
  completed, verified slice immediately, don't leave it sitting in the
  working tree (`06295bf`).
- **Slice 3 (Persistence) is implemented, Codex-reviewed, fully verified, and
  committed.** A CloudKit-compatible two-store SwiftData schema
  (`SyncedStore`/`LocalStore`, one `ModelContainer`, two `ModelConfiguration`s),
  five `@Model` record types, a new `TripCheckpoint` domain type (scoped to
  the `ActiveTrip` state-machine snapshot only), four repository ports in
  `EVApplication` (CRUD only, observation deliberately deferred to Slice 10),
  and one `@ModelActor` (`PersistenceStore`) implementing all four — see
  "Slice 3" below for the full detail, the payload-vs-flat-attribute design
  table, and the Codex findings.
- Run `git log --oneline` for the current commit list — deliberately not
  reproduced here (see the note above).
- **The sibling `EVPlannerAPI` repo's entire premise is now obsolete** — it
  was scaffolded (architecture docs only, no PHP code, not a git repo) to be
  exactly the proxy ADR-0019 just removed. Not touched by this change
  (cross-repo work stays out of scope), but it needs a decision from the
  project owner: delete it, archive it, or repurpose it. Flagged, not acted
  on.
- **Slice 4 is implemented with explicit deferrals.** See the Slice 4 section
  below and `08-IMPLEMENTATION-SLICES.md`.
- **Slice 5 (iPhone planning canvas) is implemented with explicit deferrals.**
  `EVDesignSystem` v1, submit-triggered origin/destination place search, reference
  vehicle seeding, the planning-canvas state machine, route-alternative map, and
  whole-route itinerary rows are built and covered by deterministic package tests.
  DE/EN localization uses per-module `.lproj` catalogs, and visual coverage is a
  `#Preview` matrix rather than automated snapshots. See "Slice 5" below for the
  full scope and limitations.
- **Slice 6 (charging-data disclosure UI) is implemented with explicit
  deferrals.** Runtime bundle injection is resolved by a checked-in Info.plist
  (ADR-0024); the cache-first nearby-station flow, source attribution/detail links,
  confidence, and strictly-over-one-hour fetch-time disclosure are implemented in
  localized list and detail surfaces. Device-location search, force refresh,
  corridor intelligence, and optimizer results remain deferred. See "Slice 6"
  below for the exact scope and limitations.
- **Slice 7 (charging intelligence) is implemented with explicit
  deferrals.** Corridor tiling/bbox pagination against GoingElectric,
  `ChargingSiteIdentityResolver` (same-source collapse, proximity
  reconciliation, phantom-charger `.uncertain` classification), and
  `ConstraintFilter` (connector/access/hours/power/global-exclusion). Two
  rounds of Codex review found and fixed 3 High/3 Medium/4 Low findings.
  Country-scoped exclusions remain inert until Slice 9. See "Slice 7" below.
- **Slice 8 (stop optimizer) is implemented with explicit deferrals.**
  `StopOptimizer`'s label-correcting search, `RouteEnergyProjector`,
  `PlanExplanation`/`PlanExplanationBuilder`, `PlanTripUseCase`, and a route
  comparison UI. A first fresh Codex review found 4 High correctness bugs in
  the multi-stop search itself (not stylistic issues — fixed and confirmed
  by a second review). A fixed 80% charge target, primary-route-only
  optimization, and neutral price/provider/amenity terms remain deferred to
  Slice 9/12. See "Slice 8" below for the full detail.
- **Slice 9 (pricing & country policy) is implemented with explicit
  deferrals.** `Money`/`CurrencyCode`, the full pricing/provider-policy
  domain model, `EffectivePriceResolver`/`CountryPolicyResolver`/
  `TripCostCalculator`, a `ReverseGeocodingPort`, real country-scoped
  exclusion enforcement (both exclusion-list sources), `monetaryCost`/
  `providerPreference` wired into `StopOptimizer`, and `TripPlanRevision`
  finally round-tripping a frozen plan through `TripPlanRevisionPayloadV2`.
  Two rounds of Codex review found and fixed 3 High/3 Medium findings,
  including a self-caught regression where an initial fix for one High
  finding (cross-currency price comparison) introduced a worse perverse
  incentive before being corrected. No live provider price source and no
  Settings UI for tariffs/policies — both explicitly deferred. See "Slice 9"
  below for the full detail. Slice 10 has since shipped; its later section is
  the current record.
- **The map-first UI refactor and its UI-correction pass are implemented and
  fully verified, but not yet committed.** `EVMapSheetShell` now separates
  sidebar, map, and inspector content; regular-width iPad/macOS uses native
  `NavigationSplitView`/`.inspector`, while compact iPhone retains the
  persistent bottom sheet. Native map controls, live persisted map settings,
  structured start content, navigable Profile settings, unfiltered viewport
  station discovery, and routing-backed navigation preferences are present.
  All package tests pass with warnings as errors; import checks and both
  requested platform builds succeed. Place/history persistence and saved-route
  reopening remain explicit deferrals with honest UI states. See "UI-correction
  pass" below.

## Two-repository relationship

| Repo | Path | Git | State |
|---|---|---|---|
| `EVPlanner` | this repository | yes, on `slice5/codex-implementation` (run `git log --oneline` for the current state) | Architecture and Slices 0-4 committed; Slice 5 implementation present, pending integration |
| `EVPlannerAPI` | sibling directory (not published) | **not initialized** | **Obsolete as of ADR-0019** — docs only, zero PHP code, no decision made yet on delete/archive/repurpose |

`EVPlannerAPI` was scaffolded to be a thin PHP 8.5 proxy in front of
GoingElectric (goingelectric.de), holding the API key server-side so it never
shipped in the app bundle (ADR-0009 in this repo, ADR-0001 in that one).
**ADR-0019 (this repo) supersedes ADR-0009** — GoingElectric's current API
terms require direct on-device access, so the proxy this repo exists to be no
longer has a purpose. Its implementation was already out of scope for this
session before that (do not write PHP code from an `EVPlanner` session or vice
versa, per `EVPlannerAPI/CLAUDE.md`); now its entire premise needs the project
owner's decision (delete, archive, repurpose for a different provider) —
flagged here, not acted on, since that's a decision for a human, not something
to infer from an architecture change in the other repo.

## How the architecture phase decisions were made

Ran in Plan Mode as Lead Architect. Read `CLAUDE.md`, `README.md`, all of
`docs/product/*.md` and `docs/engineering/*.md`, `.claude/settings.json`
before planning. Asked two rounds of `AskUserQuestion` (the first was
interrupted by the user for clarification, the second got full answers).
Confirmed decisions, all now recorded as ADRs:

| Decision | ADR |
|---|---|
| Min OS: iOS/iPadOS 18, macOS 15; Swift 6 language mode | 0003 |
| Single multiplatform app target, SPM module packages | 0001, 0002 |
| visionOS removed from scope (was only a template artifact) | 0003 |
| Charging data: GoingElectric via own PHP proxy (backend variant B, not embedded API key) | 0009 |
| Proxy protection: anonymous install-ID + rate-limit + cache, no login; App Attest later (needs paid Developer Program) | 0010 |
| Proxy persistence: MariaDB (station cache + quota/rate-limit counters) | `EVPlannerAPI` ADR-0003 |
| PHP: Vanilla PHP 8.5, zero runtime dependencies; Composer local-dev only (PHPUnit/PHPStan), never deployed | `EVPlannerAPI` ADR-0004 |

Deliverables from that phase:
- `docs/Architecture/00-OVERVIEW.md` through `08-IMPLEMENTATION-SLICES.md` (9 files, committed in `423b2a8`)
- `docs/adr/0001` through `0017` (11 Accepted, 6 Proposed — Proposed ADRs flip to Accepted when their slice starts and the design is validated against real code; committed in `423b2a8`)
- `EVPlannerAPI/CLAUDE.md` + `EVPlannerAPI/docs/Architecture/00-03` + `EVPlannerAPI/docs/adr/0001-0005` (not committed — `EVPlannerAPI` has no git repo yet, see above)

## Slice 0 — what was actually changed (committed in `aab074d`)

Detail:

- **`.gitignore`** — added `Packages/EVPlannerKit/.build/` and
  `Packages/EVPlannerKit/.swiftpm/`.
- **`EVPlanner.xcodeproj/project.pbxproj`**:
  - `SWIFT_VERSION` 5.0 → 6.0 (Swift 6 language mode, strict concurrency).
  - `IPHONEOS_DEPLOYMENT_TARGET` 26.5 → 18.0, `MACOSX_DEPLOYMENT_TARGET`
    26.5 → 15.0.
  - Removed `xros`/`xrsimulator` from `SUPPORTED_PLATFORMS`, `"1,2,7"` →
    `"1,2"` for `TARGETED_DEVICE_FAMILY`, removed
    `XROS_DEPLOYMENT_TARGET` entirely.
  - Added `SWIFT_TREAT_WARNINGS_AS_ERRORS = YES` **and**
    `GCC_TREAT_WARNINGS_AS_ERRORS = YES` to the project-level Debug and
    Release configs (the Clang/Obj-C one was a Codex finding — Swift-only
    warnings-as-errors left C/Obj-C warnings non-fatal).
  - Wired the local SPM package: `XCLocalSwiftPackageReference` +
    `XCSwiftPackageProductDependency` for `EVAppComposition`, linked into
    the `EVPlanner` app target's Frameworks build phase and
    `packageProductDependencies`. Verified with `xcodebuild -list`
    resolving `EVPlannerKit` and `plutil -lint`/`xmllint` on the edited
    files before trusting them.
  - New object IDs used (in case future edits need to cross-reference):
    `6C32810C6795BFB6DF892525` (package ref), `E879CFF4FEF53285200D1A72`
    (product dependency), `D0231F3565C0E883DAFFBE4B` (build file).
- **`EVPlanner/Item.swift`, `EVPlanner/ContentView.swift`** — deleted
  (Xcode template SwiftData boilerplate).
- **`EVPlanner/EVPlannerApp.swift`** — now `import EVAppComposition`,
  `WindowGroup { AppRootView() }`. No more SwiftData `ModelContainer`
  wiring here — that will move into `EVPersistence`/`EVAppComposition`
  proper in Slice 3.
- **`EVPlanner.xcodeproj/xcshareddata/xcschemes/EVPlanner.xcscheme`** —
  new shared scheme (was previously only under `xcuserdata/`, invisible
  to CI/other machines). Contains the standard Build/Test/Launch/Profile/
  Analyze/Archive actions for the three existing targets.
- **`Packages/EVPlannerKit/`** — new local SPM package, `swift-tools-version:
  6.0`, platforms `.iOS(.v18)`/`.macOS(.v15)`. 12 targets total (11 library
  targets + the app-facing `EVAppComposition` product):
  `EVCore`, `EVDomain`, `EVApplication`, `EVPersistence`,
  `EVMapKitAdapters`, `EVChargingAPIClient`, `EVDesignSystem`,
  `EVFeaturePlanning`, `EVFeatureTrip`, `EVFeatureLibrary`,
  `EVFeatureSettings`, `EVAppComposition`. Dependency graph matches
  `docs/Architecture/02-DEPENDENCY-RULES.md` exactly (this is now also
  machine-checked, see below). Only `EVAppComposition` is exported as a
  package product — enforces the composition-root rule structurally.
  Every module currently contains one placeholder source file
  (`public enum ModuleName {}` with a doc comment naming which slice will
  populate it, and the correct real imports for that module already in
  place — e.g. `EVPersistence` already `import SwiftData`). No `Tests/`
  directory exists yet (Slice 1 adds the first real tests).
  `EVAppComposition/AppRootView.swift` is a minimal SwiftUI view
  (`Text("EVPlanner")`) proving the whole module graph links and compiles
  — not real UI.
- **`scripts/verify.sh`** — rewritten. Runs `check-imports.sh`, then
  `swift test --package-path Packages/EVPlannerKit -Xswiftc
  -warnings-as-errors` (skipped with a message while `Tests/` is empty),
  then `xcodebuild clean test` for **both** `platform=iOS
  Simulator,name=iPhone 17 Pro` and `platform=macOS` by default (was
  iOS-only and had the wrong scheme name, `EVRoutePlanner`, before this
  session). Setting the `DESTINATION` env var explicitly overrides this
  and runs only that one destination — useful for fast local iteration.
  `EVPlannerUITests` execution is skipped specifically on the macOS
  destination via `-skip-testing:EVPlannerUITests` (see "Known,
  accepted limitation" below) but is still *built* there.
- **`scripts/check-imports.sh`** — new. See its own section below; this
  file went through the most review iterations this session and its
  current shape encodes several hard-won lessons.

## Slice 1 — what was actually changed

Detail (see `git log -p` for the exact commit once landed):

- **`EVCore`** — `Sources/EVCore/Units/`: `Distance`, `Speed`, `Power`,
  `Energy`, `StateOfCharge`, `Temperature`, `EnergyRate` (each `Sendable`/
  `Codable`/`Comparable`, canonical-unit storage, named factories — no bare
  `Double` crosses a module boundary, per ADR-0004's rationale extended to
  units generally) plus a `Duration.seconds` bridge
  (`Units/DurationSeconds.swift`) so the unit types can do simple
  energy/power/time arithmetic against Swift's own `Duration`.
  `Sources/EVCore/Identifiers/VehicleProfileID.swift` — thin `UUID` wrapper
  per `01-MODULES.md`. The Slice 0 placeholder `EVCore.swift` was deleted.
- **`EVDomain`** — vehicle/energy value types exactly per
  `03-DOMAIN-MODEL.md`'s "Vehicle & Energy" section (`VehicleProfile`,
  `ConnectorCapability`, `ConnectorType`, `ChargingCurve`), plus two fields
  the doc's illustrative code sample doesn't show but
  `05-PLANNING-PIPELINE.md` (stage 3) and `07-TESTING-STRATEGY.md`'s
  property-test list require to make recuperation-capping real, testable
  math rather than deferred: `EnergyModel.regenerativeBrakingLimit` and
  `EnergyModel.elevationEnergyPerMeterRise` (a single data-driven Wh/m rate,
  not full vehicle-mass physics, to stay consistent with this model's
  curve-based philosophy). `SpeedConsumptionPoint` and
  `TemperatureModifierCurve` back `EnergyModel.consumptionBySpeed`/
  `.temperatureModifier` with piecewise-linear interpolation
  (`Internal/PiecewiseLinearInterpolation.swift`, clamped at the curve's
  measured extremes). `DrivingSegment` is a Slice-1-scoped estimator input
  (distance, speed, optional elevation delta, optional ambient temperature)
  standing in for the pipeline-facing `RouteSegment`, which needs `Polyline`
  — a geo primitive out of scope until Slice 4; Slice 4 adapts a
  `RouteSegment` into a `DrivingSegment` to reuse the estimator unchanged.
  `EnergyEstimate` is exactly the type `03-DOMAIN-MODEL.md` already
  specifies. `ReachabilityEnvelope` is a new type (not yet named in
  `03-DOMAIN-MODEL.md`'s completeness table) with an explicit three-case
  `Outcome` (`stopRequired` / `allSegmentsReachable` /
  `alreadyAtOrBelowReserve`) — see the Codex findings below for why a plain
  `Bool` was rejected. The Slice 0 placeholder `EVDomain.swift` was deleted.
- **Elevation handling**: `DrivingSegment.elevationDelta` and the grade math
  in `SegmentEnergyEstimator` are fully implemented and property-tested
  (regen correctly caps at `regenerativeBrakingLimit` regardless of grade
  steepness), but every Slice 1 production call site passes `nil` — no
  elevation data source has been chosen yet (Open Decision #1,
  `08-IMPLEMENTATION-SLICES.md`), so real behavior stays neutral/zero, with
  `EnergyEstimate.confidenceNote` stating "no elevation data" explicitly
  whenever that's the case, per the user's explicit instruction for this
  slice and `03-DOMAIN-MODEL.md`'s existing note on the same point.
- **Domain services** (`SegmentEnergyEstimator`, `ReachabilityEnvelopeCalculator`,
  `ChargingDurationEstimator`) — pure functions/enums implementing pipeline
  stages 3/4/8 (`05-PLANNING-PIPELINE.md`), scoped to Slice 1 inputs (no
  `Polyline`/route types). `ChargingDurationEstimator` integrates exactly
  per curve segment (the curve is piecewise-constant power) rather than
  fixed-step numeric sampling — see Codex findings below.
- **Tests** — `Tests/EVCoreTests` (unit conversions, `VehicleProfileID`
  equality) and `Tests/EVDomainTests` (golden fixtures against two
  deterministic reference vehicles in `Fixtures/ReferenceVehicles.swift` — a
  short-range/low-power "Compact" and a long-range/high-power "Flagship" —
  plus property-based tests using a seeded xorshift64 RNG,
  `Support/SeededRandomNumberGenerator.swift`, deliberately not an external
  QuickCheck-style dependency). 43 tests total, `swift test
  -Xswiftc -warnings-as-errors` clean, `./scripts/verify.sh` clean on both
  destinations.
- **`Package.swift`** — added `EVCoreTests`/`EVDomainTests` test targets.

### Codex review findings and fixes

A `codex:rescue` read-only review (fresh thread) of the full Slice 1 diff
found 0 Critical, 1 High, 3 Medium, 1 Low. Dependency-rule boundaries
(`EVCore`/`EVDomain` import restrictions) and Swift 6 `Sendable`/
concurrency correctness were both confirmed clean. All High/Medium findings
were fixed before committing:

1. **High** — `ReachabilityEnvelope.isFeasible: Bool` conflated "you can
   travel a bounded distance, then a stop is required" (the *normal* case
   for any leg longer than the vehicle's range) with "nothing is reachable
   at all," and the property test only asserted the already-clamped output
   wasn't below the reserve — it never independently verified the
   underflow/stop-required case. Fixed by replacing the boolean with an
   explicit `ReachabilityEnvelope.Outcome` enum (`stopRequired` /
   `allSegmentsReachable` / `alreadyAtOrBelowReserve`) and rewriting the
   property test as an independent closed-form check: for a fixed,
   analytically-known consumption rate (50 km/h matches a
   `consumptionBySpeed` reference point exactly), the test derives the
   expected outcome/distance/SoC itself and compares, rather than only
   checking an invariant on the implementation's own output.
2. **Medium** — `ChargingDurationEstimator`'s original 1000-step
   midpoint-sampling integration could silently skip a curve gap or an
   uncovered endpoint narrower than one step, contradicting its own
   documented "never a silently fabricated duration" contract. Fixed by
   replacing it with exact per-curve-segment integration (the curve is
   already piecewise-constant power), which both removes the sampling-gap
   risk entirely and is more precise. Added `gapInMiddleOfCurveIsNilNotSilentlySkipped`
   and `windowSpanningTwoCurveSegmentsIntegratesExactlyPerSegment` tests.
3. **Medium** — non-positive battery capacity wasn't rejected (zero capacity
   silently produced a zero duration; negative capacity a negative one).
   Fixed with an explicit guard; added `nonPositiveBatteryCapacityIsNil`.
4. **Medium** — `ChargingCurve`'s initializer didn't enforce the "ordered"
   part of its own "ordered, non-overlapping" doc comment, so `maxPower(at:)`
   lookups could depend on input order. Fixed by sorting segments ascending
   by `socRange.lowerBound` in `init`; full overlap/gap validation remains a
   caller responsibility (documented in the type), matching every other
   `EVDomain` value type's plain-initializer style — `ChargingDurationEstimator`
   is what actually surfaces a malformed/gappy curve as an explicit `nil`.
5. **Low** (not fixed as a separate change — subsumed by fix #2, which
   replaced the numeric-integration approach the finding was about) — the
   original charging-duration tests didn't exercise non-grid-aligned curve
   discontinuities. The exact-integration rewrite has no "grid" to be
   non-aligned with; the new gap/two-segment tests cover the underlying
   concern directly.

## Slice 2 — what was actually changed

Detail (see `git log -p` for the exact commit once landed):

- **`EVCore`** — four new typed identifiers, same thin-`UUID`-wrapper
  pattern as Slice 1's `VehicleProfileID`: `TripPlanID`, `TripPlanRevisionID`,
  `ActiveTripID`, `ChargingStopID` (the last introduced here because
  `ActiveTrip.State` needs to reference *which* charging stop without
  depending on the full `ChargingStopPlan` type, which needs `ChargingStation`
  and geo primitives out of scope until Slice 7+).
- **`EVDomain`** —
  - `TripPlan`: `Status` enum (`draft`/`planned`/`active`/`completed`/
    `archived`) exactly per `03-DOMAIN-MODEL.md`'s diagram, an
    `allowedTransitions: [Status: Set<Status>]` table, and a
    `transitioning(to:)` typed-throws method (`TransitionError.forbidden`)
    that never silently no-ops on a forbidden transition. `isFavorite: Bool`
    is orthogonal to `status`, never part of the transition graph — see
    ADR-0018.
  - `TripPlanRevision`: immutable, append-only revision metadata (id,
    planID, revisionNumber, parentRevisionID, createdAt, reason,
    vehicleProfileID, constraint) per ADR-0006/0007. Deliberately does
    **not** yet model the route/charging-stop/cost/explanation "payload"
    ADR-0007 describes — those types all need geo primitives that don't
    exist until Slice 4; inventing them now would be exactly the "no work on
    later slices" the session's own instructions ruled out. A validating,
    typed-throwing `init` (and a matching custom `Decodable` — see Codex
    findings below) enforces the lineage invariant: `revisionNumber > 0`,
    and `revisionNumber == 1 ⟺ parentRevisionID == nil`.
  - `PlannerConstraint`: deliberately minimal (`reserve: StateOfCharge`
    only) — richer constraints arrive with the slices that introduce the
    types they'd reference (Provider Policy: Slice 9; Amenities: Slice 12),
    not invented speculatively here.
  - `ActiveTrip`: `State`/`PausableState` enums exactly per
    `03-DOMAIN-MODEL.md`'s diagram (`preparing → driving(legIndex) →
    approachingCharger(stopID, legIndex) → charging(stopID, legIndex) →
    driving(next) | arrived`, pause/resume, abandon), a `totalLegCount: Int`
    field enabling real (not unconditional) validation of leg progression
    and last-leg arrival, a `starting(from:totalLegCount:)` factory
    enforcing the "no headRevisionID" / "plan not `.planned`" / "no legs"
    forbidden-start cases, and a private `isAllowed(from:to:)` plus a
    validating `init`/custom `Decodable` — see Codex findings below for why
    both exist.
- **Tests** — `TripPlanTests.swift` (every allowed transition plus an
  exhaustive all-pairs sweep against an independently-written literal set of
  allowed pairs, not the production table), `ActiveTripTests.swift` (named
  allowed/forbidden cases plus an exhaustive sweep over a 17-state
  representative universe checked against an independently-written oracle
  function), `ActiveTripValidationTests.swift` and two tests appended to
  `TripPlanRevisionTests.swift` (construction and decode-corruption
  validation — see Codex findings below). 89 tests total, `swift test
  -Xswiftc -warnings-as-errors` clean, `./scripts/verify.sh` clean on both
  destinations.

### The `isFavorite` decision — ADR-0018

`docs/product/PRODUCT_SPEC.md` literally lists `favorite` as one value of a
single lifecycle-status enum, alongside `draft`/`planned`/`active`/
`completed`/`archived`. `03-DOMAIN-MODEL.md` (written during the
architecture phase) had already flagged this as a deliberate deviation —
`isFavorite` as an orthogonal `Bool` instead — but left it as Open Decision
#9, explicitly blocking Slice 2 per `08-IMPLEMENTATION-SLICES.md`. Per this
session's instructions ("Die offene Entscheidung zu isFavorite darf nicht
stillschweigend getroffen werden"), this is now formally closed as
**ADR-0018**: a single-status enum can't represent "active and favorited" or
"completed and favorited" (the two most common real cases), so `isFavorite`
stays a separate field, never part of `TripPlan.Status`'s transition graph.

### Codex review findings and fixes (three rounds)

Per `CLAUDE.md`'s workflow, Codex reviewed this slice, the fixes were
applied, and Codex reviewed the fixes again (twice, since round 2 surfaced
that round 1's fixes were only partially sufficient) before this slice was
considered done.

**Round 1** (0 Critical, 2 High, 3 Medium, 0 Low):
1. **High** — `approachingCharger(stopID: A) → charging(stopID: B)` was
   allowed for any `B`, discarding the stop identity entirely. Fixed by
   adding `legIndex` to both cases and requiring the validator to match
   both `stopID` and `legIndex` between `approachingCharger` and `charging`.
2. **High** — `charging → driving`/`charging → arrived`/`driving → arrived`
   were accepted unconditionally (no check that the next leg index was
   correct, or that arrival only happens on the actual last leg), because
   `ActiveTrip.State` alone carried no total-leg-count. Fixed by adding
   `ActiveTrip.totalLegCount` and using it in `isAllowed` to require exact
   `legIndex + 1` progression and last-leg-only arrival.
3. **Medium** — `ActiveTripTests.swift`'s hand-picked cases didn't happen to
   cover the cross-stop bug above. Fixed by adding an exhaustive sweep over
   a representative state universe against an independently-written oracle
   function (not calling production `isAllowed`), plus direct regression
   tests for both High findings.
4. **Medium** — `TripPlanTests.swift`'s exhaustive test compared production
   output against `TripPlan.allowedTransitions` — the same table the
   production code itself uses, so a wrong entry would pass undetected.
   Fixed by replacing it with a literal, independently-written expected-pairs
   set.
5. **Medium** — `TripPlanRevision`'s initializer didn't enforce the
   `revisionNumber`/`parentRevisionID` lineage invariant ADR-0006 requires.
   Fixed by making `init` a validating, typed-throwing initializer.

**Round 2** (re-review of the round-1 fixes; 0 Critical, 2 High found —
both **new**, surfaced by the fixes themselves, not leftover from round 1):
1. **High** — `ActiveTrip`'s public `init` didn't validate `totalLegCount`
   or `state`'s `legIndex` bounds itself, so an invalid `ActiveTrip` (e.g.
   `totalLegCount: 0`, or a `legIndex` outside `0..<totalLegCount`) was
   directly constructible, bypassing the bounds `isAllowed` implicitly
   assumed already held. Fixed by making `init` validate
   (`ValidationError.nonPositiveLegCount`/`.legIndexOutOfBounds`) before
   assigning any stored property.
2. **High** — Both `ActiveTrip` and `TripPlanRevision`'s validating `init`s
   were bypassed entirely by `Decodable` synthesis, which assigns stored
   properties directly and never calls a type's own initializer — so
   persisted/synced data could still produce an invalid instance even after
   `init` itself validated. Fixed by adding explicit `CodingKeys` and a
   custom `init(from decoder:)` on both types that decodes then routes
   through the same validating `init`, wrapping any validation failure in
   `DecodingError.dataCorrupted`. Added decode-corruption tests
   (`ActiveTripValidationTests.swift`, `TripPlanRevisionTests.swift`) that
   start from a real encoded valid instance and mutate just the field under
   test via `JSONSerialization`, rather than hand-guessing the JSON shape.

**Round 3** (re-review of the round-2 fixes): both remaining High findings
confirmed **closed**, including through the `Decodable` path; the
decode-corruption tests confirmed to genuinely detect validation bypass
(not passing for an unrelated reason); one non-blocking test-completeness
note (paused-`approachingCharger`/`charging` bounds weren't independently
tested, only paused-`driving`) — closed anyway since it was a one-line fix.
Overall verdict: ready to commit, no unresolved Critical/High findings
(`CLAUDE.md` Definition of Done item 9).

## GoingElectric architecture pivot (ADR-0019)

This subsection records the state when ADR-0019 was adopted, before Slice 4;
the later Slice 4 section is the current implementation status. GoingElectric's API
usage terms require direct on-device access rather than the server-side proxy
ADR-0009 chose. At that point this was a documentation/architecture change, not a slice —
`GoingElectricClient` itself is not implemented (it needs `ChargingStationPort`,
full `ChargingStation`, and geo primitives that don't exist until Slice 4/7);
writing that code now would be exactly the "no work on later slices"
discipline this project already follows, applied to a new area. What changed:

- **`docs/adr/0019-direct-device-goingelectric-access-no-proxy.md`** (new) —
  the decision, all ten requirements from the request translated into
  architecture language, and the honest tradeoffs: the API key is now
  extractable from the compiled binary (accepted, terms-driven, not a
  rejected risk anymore), GoingElectric's rate limit is now a single shared
  budget across every install with no server-side shaping available, and
  corridor-query tiling now runs per-device instead of once server-side.
- **ADR-0009, ADR-0010** — marked `Superseded by ADR-0019`, left in place as
  historical record, not deleted (the reasoning was valid for the
  circumstances that held at the time).
- **`06-API-CONTRACT.md`** — fully rewritten: cache/TTL/freshness behavior,
  attribution/linking requirements, cache deletion triggers, what a persisted
  route may retain, failure handling, on-device corridor tiling. Deliberately
  does **not** assert GoingElectric's exact endpoint paths/response shape as
  fact (unlike the old proxy contract, which got to invent its own shape,
  this one must match a real upstream — confirm against GoingElectric's
  current docs at Slice 6/7 implementation time).
- **`01-MODULES.md`, `00-OVERVIEW.md`, `05-PLANNING-PIPELINE.md`** — updated
  `EVChargingAPIClient`'s description (direct GoingElectric client, not an
  `EVPlannerAPI` client) and the corridor-query pipeline stage (tiling now
  on-device).
- **`07-TESTING-STRATEGY.md`** — golden-fixture section updated (no more
  lockstep-with-sibling-repo fixture requirement); new section listing the
  required TTL-boundary, age-disclosure, attribution/link, merged-source-
  labeling, cache-deletion-trigger, and minimal-snapshot-persistence tests —
  documented ahead of the implementation that will need them, per this
  request's explicit ask that Codex review "TTL-, Quellen- und Link-Tests."
- **`04-PERSISTENCE-AND-SYNC.md`** — new section making the existing
  `LocalStore`-only placement of `ChargingStationCacheRecord`/
  `RawProviderPayloadRecord` an explicit, permanent constraint (not just
  today's default) with `fetchedAt`/`expiresAt`/deletion-trigger detail; the
  revision-payload section now states the minimal-snapshot rule for what a
  persisted route may retain from a GoingElectric record.
- **`08-IMPLEMENTATION-SLICES.md`** — Slice 6 redefined (direct client, not
  proxy skeleton); "GoingElectric terms of use" open decision marked
  Resolved (ADR-0019); "`EVPlannerAPI` hosting and TLS" marked Void (no
  proxy to host); the engineering-constraint enforcement map's two rows for
  "no secrets"/"backend boundary" updated to state the scoped exception
  rather than pointing at now-superseded ADRs.
- **`CLAUDE.md`** — both affected Engineering constraints bullets ("No
  secrets in the app bundle" / "Server-side credentials... behind a backend
  boundary") now carry an explicit, narrow, ADR-0019-scoped exception for
  GoingElectric specifically — the rule still applies to everything else.
- **`Config/GoingElectric.xcconfig.example`** (then new and checked in; superseded
  and removed by ADR-0021/Slice 4) + `.gitignore`
  entry for the real, not-checked-in `Config/GoingElectric.xcconfig` — the
  key-configuration mechanism requirement, implemented now since it needs no
  not-yet-built types, unlike the client code itself.
- **`EVPlannerAPI` sibling repo** — flagged as obsolete in this file (see
  "Two-repository relationship" above), not touched, not deleted — that's the
  project owner's call.

No Swift source under `Packages/EVPlannerKit/` changed — `swift test`,
`check-imports.sh`, and `verify.sh` were re-run as a pure regression check
(same 89 tests, same result as after Slice 2) since this was a documentation/
config-only change.

**Post-commit fix (Codex stop-hook review, before this session ended):** the
first version of ADR-0019/`06-API-CONTRACT.md`/`04-PERSISTENCE-AND-SYNC.md`/
`07-TESTING-STRATEGY.md` stated cache deletion happens "unconditionally and
immediately" at `expiresAt` for all three triggers. Codex's stop-time review
correctly caught that this is an impossible requirement for the expiry
trigger specifically: iOS/macOS cannot guarantee an app executes code at an
arbitrary future wall-clock instant while suspended or terminated, so
"physical deletion exactly at `expiresAt`" isn't something Slice 6 could ever
actually satisfy or test. Fixed by splitting the guarantee in all four docs:
**logical invalidation** (an expired entry is never read back as usable data,
checked at every read regardless of row state) is immediate and
unconditional for all three triggers; **physical row deletion** is
synchronous/immediate for logout and API-usage-disabled (both are
foregrounded user actions) but best-effort/opportunistic for expiry (next
launch, next access, or next background-refresh opportunity). The actual
requirement — never serve GoingElectric data past the 24-hour ceiling — is
fully satisfied by the logical-invalidation guarantee alone; the physical
deletion guarantee only needed to be honest about what's actually achievable.

**Second post-commit fix (Codex stop-hook review, round 2):** the round-1 fix
above still lumped "GoingElectric API usage disabled" together with logout as
uniformly a "foregrounded user action" with a synchronous/immediate
guarantee. Codex correctly caught that this conflated two different things:
a user-initiated in-app toggle (genuinely foreground, genuinely synchronous)
and GoingElectric *externally* revoking/rotating the key on their end
(not a foreground action at all — the app can only learn about it by
attempting a request and getting an auth failure, which can happen at an
arbitrarily delayed, unbounded time if the app is backgrounded or offline).
Fixed across ADR-0019/`06-API-CONTRACT.md`/`04-PERSISTENCE-AND-SYNC.md`/
`07-TESTING-STRATEGY.md` by splitting the third trigger into two: **locally-
initiated disablement** (foreground, synchronous, same as logout) and
**externally-initiated revocation** (detected only on the next failed
request; before detection, the cache correctly continues under ordinary TTL
rules, not a gap; upon detection — which necessarily happens while the app is
executing — both logical invalidation and physical deletion become immediate
and synchronous). The pattern across both fixes: don't claim a guarantee the
platform or an external actor's behavior can't actually make true — the
correction always comes down to being precise about *when* an immediate
guarantee is actually enforceable versus best-effort/detection-gated.

**Third post-commit fix (Codex stop-hook review, round 3):** round 2's fix
said, on detecting a revocation, "the affected cache" is invalidated/deleted
— which reads as scoped to the one record involved in the failing request.
Codex correctly caught that this is wrong given the actual design: there is
exactly **one** GoingElectric API key, shared across every request this app
makes, so a confirmed revocation invalidates everything fetched with it, not
one station. Fixed across ADR-0019/`06-API-CONTRACT.md`/
`04-PERSISTENCE-AND-SYNC.md`/`07-TESTING-STRATEGY.md`: a single detected
401/403 now explicitly triggers a full-cache wipe (every
`ChargingStationCacheRecord`/`RawProviderPayloadRecord` row, not a query
scoped to the failing request's station), and the test plan requires
asserting this against multiple distinct fixture entries — a test that only
checked the one record tied to the failing request would have passed even if
the implementation left every other cached row untouched, exactly the gap
this closes.

**Fourth post-commit fix (Codex stop-hook review, round 4):** round 3's fix
introduced its own new problem: "a single detected `401`/`403` triggers a
full-cache wipe" treats *any* `403` as proof of revocation. Codex correctly
caught that `403` commonly means "authenticated but not authorized for this
specific resource/action" (a request-specific denial), not "the credential
is globally dead" — and that this document already says elsewhere it doesn't
assert GoingElectric's exact response semantics, so asserting "401/403 =
revocation" contradicted that same document's own stated posture. Fixed
across ADR-0019/`06-API-CONTRACT.md`/`04-PERSISTENCE-AND-SYNC.md`/
`07-TESTING-STRATEGY.md`: the full-cache-wipe trigger now requires a
**provider-confirmed revocation classification** (the specific response
GoingElectric documents as meaning "this credential is invalid," confirmed
against their real API at Slice 6/7 implementation time) — a bare `401`/`403`
that doesn't match that classification is handled as an ordinary per-request
transport error with no cache-wide effect. The test plan now has two cases
instead of one: a non-matching auth failure that must leave the rest of the
cache untouched, and a classified revocation that must wipe everything.

Four rounds on one requirement is a pattern worth naming: each fix corrected
a real, specific overreach (impossible timing guarantee → wrong trigger
category → wrong invalidation scope → wrong trigger classification) rather
than a vague "be more careful" note. Get precise about exactly what's being
claimed before writing the guarantee down, especially for anything
destructive (a full-cache wipe) or physically impossible (guaranteed
execution at an exact instant) — both classes of mistake recurred here.

## Slice 3 — what was actually changed

Detail (see `git log -p` for the exact commit once landed):

- **`EVCore`** — `TripCheckpointID`, same thin-`UUID`-wrapper pattern as every
  prior typed identifier.
- **`EVDomain`** —
  - `TripCheckpoint` (new type): the synced, coarse-grained projection of
    `ActiveTrip` `04-PERSISTENCE-AND-SYNC.md` already named but never
    field-shaped. Deliberately scoped to the state-machine snapshot only
    (`id`, `tripPlanID`, `activeTripID`, `revisionID`, `state`,
    `recordedAt`) — no coordinate or live-progress data, since
    `NavigationProgress` needs `Coordinate`/geo primitives that don't exist
    until Slice 4, matching the scope discipline Slice 1/2 already
    established for elevation/route content.
  - `TripPlan.Status` and `TripPlanRevision.Reason` gained explicit
    `RawRepresentable<String>` conformance (additive, non-breaking) so
    `EVPersistence` has a stable, explicit string to persist instead of
    relying on `Codable`'s case-name encoding.
  - `ChargingCurve` (+`Segment`), `EnergyModel`, `VehicleProfile`, `TripPlan`,
    `TripPlanRevision`, and `ActiveTrip` gained `Hashable` (implies
    `Equatable`) — needed for persistence round-trip test assertions
    (`fetched == original`); a trivial, zero-risk addition since every
    stored property they contain was already `Hashable`.
- **`EVApplication`** — four repository port protocols
  (`VehicleProfileRepository`, `TripPlanRepository`, `ActiveTripRepository`,
  `TripCheckpointRepository`) plus `RepositoryError`. **Deliberately CRUD
  only** — "observation" (an `AsyncSequence` of changes), which
  `01-MODULES.md`'s port description mentions, is deferred to Slice 10's
  `ActiveTripSession` actor, the first and only planned consumer of live
  observation; adding it speculatively here would be exactly the "no work on
  later slices" scope creep this project's slices have consistently avoided.
  The Slice 0 placeholder `EVApplication.swift` was deleted (real content now
  exists).
- **`EVPersistence`** —
  - Two-store `ModelContainer` (`PersistenceContainerFactory`): one
    container, two `ModelConfiguration`s (`SyncedStore`/`LocalStore`), each
    with its own `Schema` subset, per `04-PERSISTENCE-AND-SYNC.md`'s code
    sample. `cloudKitDatabase: .none` for **both** configurations for now
    (not `.automatic` for `SyncedStore` as that sample's illustrative code
    shows) — no paid Apple Developer Program membership exists yet
    (`PLATFORM_STRATEGY.md`), so `.automatic` today would fail at runtime
    with no entitlement to back it. The schema itself is already written to
    CloudKit's constraints (ADR-0005), so flipping this later is additive,
    not a redesign. `syncedStoreURL`/`localStoreURL` parameters let a caller
    (test or production) pin each store to an explicit on-disk file.
  - Five `@Model` record types, with a deliberate split on how each
    represents its domain content:

    | Record | Shape |
    |---|---|
    | `TripPlanRecord` | Fully flat columns — `TripPlan.Status` has no associated values, maps directly to a `statusRaw` column. No payload blob. |
    | `TripPlanRevisionRecord` | Exactly ADR-0007's own code sample: `id`/`planID`/`revisionNumber`/`parentRevisionID`/`createdAt`/`reasonRaw`/`schemaVersion` as columns; `vehicleProfileID`+`constraint` (the only revision content that exists *today* — route/stops/cost/explanation are still Slice 4+) go into a versioned `TripPlanRevisionPayloadV1` in `payload: Data` (`.externalStorage`). |
    | `VehicleProfileRecord`, `ActiveTripRecord`, `TripCheckpointRecord` | `ActiveTrip.State`/`PausableState` (enums with associated values) and `VehicleProfile`'s nested curve/unit types have no native `@Model` attribute representation, so the whole domain value is encoded directly into `payload: Data` (`.externalStorage`); queryable columns are only `id` and whichever foreign key the actual query need requires (`tripPlanID` on the latter two). A `schemaVersion` column is present for forward-compatibility even though only one version exists today. |

  - No SwiftData `@Relationship` is used anywhere in this slice — every
    foreign key (`tripPlanID`, `planID`, etc.) is a plain `UUID` column. This
    sidesteps the CloudKit relationship-optionality/delete-rule constraints
    entirely (nothing to violate if there's no relationship), and every real
    query need named in the architecture docs ("revisions for this plan",
    "the active trip for this plan") is a foreign-key equality lookup, not a
    graph traversal.
  - `PersistenceStore`: a single `@ModelActor` implementing all four
    repository protocols against the shared container. One actor, not one
    per aggregate — SwiftData routes each `@Model` type to its correct store
    transparently through one `ModelContext`, so splitting into multiple
    actors would add concurrency-boundary overhead with no concurrency
    benefit (YAGNI); a future slice can split it if a real contention
    problem ever appears. `appendRevision`/`TripCheckpointRepository.save`
    always insert, never look up an existing record to update — enforcing
    ADR-0006's/the checkpoint's append-only-immutable invariant at the
    implementation level, not just in the port method's name.
- **Tests** — `EVDomainTests/TripCheckpointTests.swift` (Codable round-trip
  across every `ActiveTrip.State` case shape, including both
  associated-value cases). New `EVPersistenceTests` target: one roundtrip
  suite per record type (save/fetch equality, update-in-place-not-duplicate,
  delete, foreign-key lookup), `TripPlanRevisionRoundtripTests` (append-only
  behavior — two revisions for one plan both survive; ADR-0007's own stated
  schema-version-1-decodes-correctly requirement; an unknown-schema-version
  failure test), `RestoreAfterRestartTests` (file-backed stores at a temp
  URL — save via a first container/store, discard both, open a **second**,
  independently-constructed container/store at the same files, assert full
  field equality — the actual mechanical proof `07-TESTING-STRATEGY.md`
  requires, not just an in-memory-container sanity check), and
  `CloudKitSchemaLintTests` (no entity declares a uniqueness constraint,
  reflected via `Schema.Entity.uniquenessConstraints`; `ActiveTripRecord` is
  declared only in `PersistenceContainerFactory.localRecordTypes`, never
  `syncedRecordTypes`, and vice versa for the four `SyncedStore` record
  types, plus three duplicate-id/identity-mismatch regression tests added
  during the Codex review pass below). 121 tests total (89 from Slices 1–2 +
  2 `TripCheckpoint` + 30 `EVPersistenceTests`), `swift test -Xswiftc
  -warnings-as-errors` clean, `./scripts/verify.sh` clean on both
  destinations (exit 0, zero real compiler warnings, zero errors — confirmed
  by grepping the full log for `: warning:`/`: error:` rather than trusting a
  truncated terminal tail). Every `EVPersistenceTests` `@Suite` carries the
  `.serialized` trait — see the Codex section below for the flaky-crash
  finding that made this necessary.
- **Docs** — `08-IMPLEMENTATION-SLICES.md` (Slice 3 marked done, the
  `TripCheckpoint`/observation-deferral scope note added);
  `04-PERSISTENCE-AND-SYNC.md` (removed the stale `FavoriteRecord` row —
  ADR-0018, decided in Slice 2, already settled `isFavorite` as a
  `TripPlanRecord` field, not a separate synced aggregate; the table
  predated that decision).

### Codex review findings and fixes

A `codex:rescue` read-only review (fresh thread) of the full Slice 3 diff
found 1 High, 3 Medium (0 Critical, 0 Low). All fixed before committing:

1. **High** — `PersistenceStore.appendRevision` (`ADR-0006`) inserted a new
   `TripPlanRevisionRecord` unconditionally, never checking whether a record
   with the same `id` already existed. Since SwiftData/CloudKit have no
   uniqueness constraint (ADR-0005), a caller passing a duplicate id could
   silently produce two coexisting records under one revision identity,
   making `fetchRevision(id:)` ambiguous and violating the append-only
   guarantee the method's own doc comment already claimed but didn't
   enforce. Fixed by fetching for an existing record first and throwing
   `PersistenceError.invalidRecord` if one exists. Applied the identical fix
   to `TripCheckpointRepository.save` (not itself flagged, but the same
   "always inserts, never checked" gap against the same "immutable once
   written" claim) for consistency. Added
   `appendingADuplicateRevisionIDThrowsRatherThanCoexisting` and
   `savingADuplicateCheckpointIDThrowsRatherThanCoexisting` regression tests.
2. **Medium** (×3, same defect class across three record types) —
   `ActiveTripRecord`/`TripCheckpointRecord`/`VehicleProfileRecord`'s
   `toDomain()` decoded and returned `payload` unconditionally, never
   checking that the payload's own identity fields agreed with the record's
   queryable columns used to select/order it. A malformed or
   independently-corrupted record (columns and payload disagreeing) would
   be returned as if it matched the identity that selected it, rather than
   failing loudly. Fixed by adding an explicit equality guard in each
   `toDomain()` (`id`/`tripPlanID` for `ActiveTripRecord`; `id`/`tripPlanID`/
   `recordedAt` for `TripCheckpointRecord`; `id`/`name` for
   `VehicleProfileRecord`), throwing `PersistenceError.invalidRecord` on
   mismatch. Added a literal-reproduction regression test for the
   `ActiveTripRecord` case (`fetchThrowsWhenPayloadIdentityDisagreesWithColumns`
   — constructs the mismatch directly against the record type, bypassing the
   mapper, since the mapper itself cannot produce this state) as the
   representative case for this defect class; the other two follow the exact
   same pattern and were verified by code inspection plus the shared guard
   logic, not independently re-tested line-for-line.

**Post-fix verification found an unrelated, pre-existing flakiness, not a
regression from the fixes above:** a full `./scripts/verify.sh` run after
applying the four fixes exited 1 with `swiftpm-testing-helper ... exited
with unexpected signal code 11` (SIGSEGV) inside `swift test` — reproduced
intermittently (~1-in-4) across repeated full, unfiltered `swift test` runs,
never once when `EVPersistenceTests` was run filtered/alone. This points at
SwiftData/CoreData's underlying stack under this project's default heavy
test parallelism, when many independent in-memory `ModelContainer`s are
created concurrently across sibling suites in one process — not a logic bug
in this slice's code (every test uses its own fresh, isolated container; no
shared mutable state exists between them). Fixed by adding the `.serialized`
trait to every `EVPersistenceTests` `@Suite`, which serializes execution
*within* each suite and reduces the number of `ModelContainer`s that can be
under construction at the same literal instant. Verified by reproducing the
crash's absence, not just its fix in the abstract: 5 consecutive full
`swift test` runs and one full `./scripts/verify.sh` run, all clean, after
the trait was added (compare: the crash surfaced within the first 2 of ~5
full runs before it).

## Slice 4 — what was actually changed

Slice 4 delivered the route-adapter vertical slice and absorbed the
GoingElectric client/cache/config work originally assigned to Slice 6. It is
code-complete for the implemented scope, with the limitations below remaining
explicit rather than being counted as completed work.

- **`EVCore`** — `Coordinate`, great-circle distance, `Polyline` geometry/splitting,
  and UUID-backed `WaypointID`, `RouteCandidateID`, and `ChargingSiteID`.
- **`EVDomain` route model** — `Waypoint`, `RouteRequest`, `RouteSkeleton`,
  `RouteCandidate`, and `RouteSegment`. `RouteSegment` includes optional elevation,
  ambient temperature, and energy estimate. `RouteSegmentizer` preserves MapKit
  step boundaries, samples at approximately 1 km, and uses one honest route-average
  speed (`distance / time`) because MapKit supplies no per-step time/speed/road
  class. `SegmentEnergyEstimator` now composes independent missing-elevation and
  missing-temperature confidence notes with `"; "`.
- **Charging domain model** — `OrganizationRole`, `OrganizationIdentity`,
  `AccessRestriction`, `OpeningHours`, `Freshness`, `ChargingDataObservation`,
  `DataConfidence`, `ChargingSiteIdentity`, and `ChargingStation`. Slice 4 mappings
  are deliberately single-source: one observation and `.singleSource` confidence;
  multi-source merge/dedup is not claimed.
- **`EVApplication`** — directions, charging-station, cache, secret, and clock ports
  with typed errors. `PreviewRouteEnergyUseCase` composes `DirectionsPort`,
  `VehicleProfileRepository`, `SegmentEnergyEstimator`, and
  `ReachabilityEnvelopeCalculator`, returning
  `PreviewRouteEnergyUseCase.RouteEnergyPreview` (`candidate` + `envelope`).
- **`EVMapKitAdapters`** — `MapKitDirectionsAdapter` behind `DirectionsPort`.
  MapKit route objects are immediately extracted through the `RouteSource` DTO seam
  (ADR-0020). A no-waypoint request enables alternatives; waypoint requests are
  sequential per-leg calls with alternatives disabled and are stitched into one
  candidate because MapKit has no waypoint API. Cancellation bridges task
  cancellation to `MKDirections.cancel()` through an `NSLock`-guarded box.
- **`EVChargingAPIClient`** — direct radius requests to
  `https://api.goingelectric.de/chargepoints/`, query-parameter authentication,
  supported plug filtering (`Typ2`, `CHAdeMO`), defensive decoding/normalization,
  typed error classification, and fixed-24h `GoingElectricCache`. `ge_id` remains
  the opaque upstream observation ID while each normalized station gets a fresh
  local `ChargingSiteID`; provider detail links are normalized from `//…` to HTTPS.
- **`EVPersistence`** — `ChargingStationCacheRecord` in `LocalStore` only, carrying
  upstream ID, coordinates, fetch/expiry dates, schema version, and encoded station
  payload. Storage upserts by upstream ID. Reads enforce `now < expiresAt`; equality
  is expired. `RawProviderPayloadRecord` was deliberately not added because no port
  or use case consumes raw payload storage.
- **Configuration/composition** — provider-neutral, git-ignored
  `Config/Secrets.xcconfig` with checked-in `Secrets.template.xcconfig`, plus
  `SecretProviding`, `ClockProviding`, `InfoPlistSecretProvider`, `SystemClock`, and
  `AppConfiguration` seams (ADR-0021). This is configuration, not access control;
  an app-bundled key remains statically extractable.

### Slice 4 test coverage

Tier A tests cover geo primitives, segmentation, charging domain shapes, estimator
confidence, and the route-energy use case. Tier B tests cover MapKit DTO mapping,
leg stitching/cancellation/errors, GoingElectric query/mapping/error behavior,
cache TTL policy, SwiftData cache round-trip/upsert/expiry/radius/full deletion, and
secret-file hygiene. These suites use fake sources/transports/clocks/secrets and do
not contact live providers.

Tier C live MapKit and GoingElectric smoke tests were not written in Slice 4 and
remain a deferred follow-up.

### Known limitations and explicit deferrals

- GoingElectric exposes no access-restriction field, so mapped access is `.unknown`.
  It also exposes no freshness timestamp: `fetchedAt` is the app's fetch time, and
  `verified` is only a user-verification flag.
- GoingElectric documents no standalone station-by-ID lookup; `station(id:)`
  reports `.providerFailure` rather than guessing a URL.
- Only one unpaginated radius request is implemented. `startkey` pagination and
  bbox/corridor tiling are deferred; corridor decomposition moves to Slice 7.
- The provider's credential-revocation signature is unconfirmed. Every 401/403 is
  an ordinary per-request `.credentialRejected`, never a cache-wide revocation.
- Runtime secret injection is unresolved: the xcconfig is linked and its build
  setting resolves, but generated Info.plist synthesis drops the custom key, so
  `InfoPlistSecretProvider` cannot yet read it. This blocks the first real screen
  that constructs the client, not the Slice 4 libraries.
- Source attribution and over-one-hour age-disclosure UI move to Slice 6 after
  Slice 5 supplies station surfaces. Cross-source merge/dedup moves to Slice 7.
- `RawProviderPayloadRecord` remains deferred until a real consumer exists.

## Slice 5 — what was actually changed

Slice 5 delivered the first planning UI vertical slice. It is complete for the
implemented scope below; place autocomplete, current location, charging-stop
selection, full macOS composition, broader localization, and automated visual
regression testing are not counted as delivered work.

- **Dependency boundary** — feature modules may now depend on `EVCore` and
  `EVDomain` as well as `EVApplication` and `EVDesignSystem` (ADR-0022). This lets
  planning render `RouteCandidate`, `ReachabilityEnvelope`, `Distance`, and
  `StateOfCharge` from application use-case results without duplicating every
  domain shape. `EVDesignSystem` remains barred from `EVDomain`, and feature modules
  remain barred from adapters and persistence.
- **`EVDesignSystem` v1** — concrete spacing, radius, typography, and semantic-color
  tokens; locale-aware distance, duration, energy, power, speed, state-of-charge,
  and temperature formatters; reusable section/stat/confidence and
  empty/error/loading components; stable planning/state accessibility identifiers.
- **Place search and vehicle setup** — `PlaceSuggestion`, `PlaceSearchPort` and
  typed `PlaceSearchError`, `SearchPlacesUseCase`, a cancellation-aware
  `MKLocalSearchPlaceSearchAdapter` with a MapKit-free DTO/source seam, and
  `SeedDefaultVehicleProfilesUseCase` backed by `ReferenceVehicleCatalog`. Origin
  and destination use the same search path.
- **Planning model** — `PlanningCanvasModel` owns idle/searching/routing/loaded/
  failed state, origin and destination selection, vehicle loading/default seeding,
  starting SoC, task cancellation and stale-result suppression, route-energy
  preview orchestration, and typed user-facing failure mapping.
- **Planning views** — submit-driven origin/destination search fields, vehicle and
  starting-SoC controls, plan action bar, route-alternative MapKit map, and an
  itinerary with one row for each complete `RouteCandidate`. A row summarizes total
  distance, expected travel time, total estimated energy, and reachability; it does
  not expose the adapter's raw approximately-1-km energy segments as itinerary rows.
- **Localization** — English is the Swift package default; `EVDesignSystem` and
  `EVFeaturePlanning` own German and English
  `Resources/{en,de}.lproj/Localizable.strings` files (ADR-0023). Minimal
  reproductions showed `.xcstrings` was only raw-copied by this toolchain's
  `swift build`/`swift test`, causing lookups to fail, while `.lproj` resources work
  in both SwiftPM command-line and Xcode builds.
- **Tests and previews** — `EVDesignSystemTests` covers formatter goldens and
  accessibility-ID uniqueness; `EVApplicationTests` covers search and default
  seeding; `EVMapKitAdaptersTests` covers place mapping, errors, validation, limits,
  and cancellation; `EVFeaturePlanningTests` covers the model state machine and
  error mapping. The deterministic `#Preview` matrix covers empty, routing, loaded,
  and error states in light/dark appearance and accessibility Dynamic Type.

### Known limitations and explicit deferrals

- Place search runs only when the user submits a field. There is no search-as-you-
  type/autocomplete integration through `MKLocalSearchCompleter`.
- There is no `LocationPort` or current-location origin. Origin is entered through
  the same submit-triggered search as destination.
- The itinerary reports when reachability requires a stop but does not select or
  display charging stops. Charging-stop optimization/selection remains Slice 8.
- macOS composition is deliberately minimal. Slice 14 owns the real workstation
  sidebar, workspace, inspector, commands, keyboard interactions, and multiwindow
  layout.
- Localization is DE/EN only, with per-module `.lproj` catalogs rather than
  `.xcstrings`. Whether to add more languages remains open for a later slice.
- There is no automated visual or snapshot test suite. Visual checking uses the
  `#Preview` matrix only; `check-imports.sh` forbids the external package dependency
  a snapshot-testing library would require.

## Slice 6 — what was actually changed

Slice 6 delivered the charging-data disclosure vertical slice on top of the Slice
5 planning surfaces. It is complete for the implemented scope below; device-derived
location search, force refresh, corridor intelligence, cross-source merge/dedup,
and charging-stop optimization are not counted as delivered work.

- **Runtime configuration** — ADR-0024 closes ADR-0021's runtime injection gap.
  Debug and Release now use a checked-in `EVPlanner/Info.plist` that reproduces the
  platform key sets captured from real generated Debug builds and adds the
  xcconfig-backed custom key. `GENERATE_INFOPLIST_FILE` is disabled, and an Xcode
  synchronized-folder membership exception prevents the plist from also being
  copied as a resource. This remains configuration, not access control; a bundled
  key is statically extractable.
- **Age and cache policy** — `ChargingDataAgePolicy` is the shared source of truth
  for the fixed 24-hour cache TTL and the disclosure threshold. Fetch time is shown
  only when data is strictly more than one hour old; exactly one hour remains
  recent. `GoingElectricCache.ttl` now derives from that policy instead of owning a
  duplicate literal.
- **Nearby-station use case** — `FindNearbyChargingStationsUseCase` reads the cache
  first and uses the live `ChargingStationPort` only on a miss, stores live results
  with a 24-hour expiry, rejects stations with no observations, and returns
  station data together with confidence, source attribution/detail links, and the
  age-disclosure decision.
- **Station model and state** — `ChargingStationsModel` owns idle, loading, loaded,
  and failed states, selected-station presentation, cancellation, stale-result
  suppression, and localized mapping of typed charging-provider failures. Its
  search accepts coordinate, radius, and connector filters from the caller.
- **Disclosure UI** — reusable `EVSourceAttributionView` and `EVDataAgeLabel`
  components provide localized, accessible source/link and age presentation. The
  station list covers idle/loading/empty/loaded/error states; rows show connector
  and maximum-power summaries, confidence, first-source attribution, and age when
  required. The detail sheet shows operator/provider identity, connectors, access,
  opening hours, confidence, every attribution, and age, with stable accessibility
  identifiers and deterministic light/dark previews.

### Known limitations and explicit deferrals

- There is no `LocationPort` or current-location-based station search. Coordinate,
  radius, and connector filters are supplied by the caller rather than derived
  from device location.
- A cache hit always wins. There is no force-refresh action that bypasses a valid
  cached result.
- Corridor tiling/bbox decomposition, pagination, and multi-source merge/dedup
  remain Slice 7.
- `StopOptimizer`-driven detour, charge duration, reason-selected, and alternative
  results remain Slice 8. The detail view states that these planning results are
  not available yet instead of rendering empty sections.

## Slice 7 — what was actually changed

Slice 7 delivered the charging-intelligence query and deterministic candidate-
preparation pipeline. It is complete for the implemented scope below; real routed
detour distance, optimizer selection, and country-policy resolution are not counted
as delivered work.

- **`EVCore`** — `BoundingBox` provides containment, union, center, and corridor-
  width expansion primitives; `ISOCountryCode` supplies the typed country value
  needed by scoped exclusion rules.
- **`EVDomain`** — `RouteCorridor` and `CorridorTiler` produce ordered overlapping
  bbox tiles with a maximum span. `ChargingSiteIdentityResolver` collapses shared
  source/upstream IDs, reconciles proximate records on operator or connector
  agreement, and marks disagreements uncertain. `ExclusionRule`/`ExclusionScope`
  model global and country policy, while `ConstraintFilter` applies connector,
  access, hours, minimum-power, and global-exclusion rules.
- **`EVApplication`** — `ChargingStationPort` now exposes corridor lookup.
  `FindChargingStopCandidatesInCorridorUseCase` composes live corridor fetch,
  identity resolution, and constraint filtering without using the coordinate+
  radius cache, whose key cannot represent a tiled query.
- **`EVChargingAPIClient`** — `GoingElectricClient` issues bbox requests
  sequentially in tile order, pages full 500-entry responses with a hard 10-page
  bound per tile, maps through the existing provider mapper, and deduplicates the
  merged result by source plus upstream station ID. The provider documents
  `startkey` but not its continuation semantics, so the implementation explicitly
  interprets it as the running raw-result offset for the tile.
- **Tests** — domain fixtures cover tiling, identity reconciliation/phantom
  classification, and every implemented constraint. Client contracts cover empty,
  single/multiple-tile, pagination/cap, and cross-tile dedup behavior. Application
  tests verify exact resolver/filter composition, empty results, and unwrapped
  provider errors.

### Known limitations and explicit deferrals

- Country-scoped exclusions remain inert until Slice 9's
  `CountryPolicyResolver` supplies real per-station country resolution.
- Real routed detour distance and optimizer selection remain Slice 8+.
- The GoingElectric `startkey` offset interpretation must be revisited if the
  provider publishes different continuation semantics.

### Codex review findings and fixes (two rounds)

A fresh `codex:codex-rescue` review found 3 High, 3 Medium, and 4 Low findings
before this slice was committed; all were fixed and confirmed by a second
fresh review. The two most significant: `ChargingSiteIdentityResolver`'s
group-agreement check only required *some* pair in a proximity group to
agree, letting a genuinely conflicting third member merge in via two other
members' agreement — fixed to require agreement across the whole group.
`CorridorTiler` could silently produce a tile wider than its own documented
`maxTileSpan` cap for a long gap between consecutive route vertices — fixed
with recursive bisection (depth-capped for termination against pathological
inputs). Also fixed: a stale-`.verified`-confidence bug in same-source
collapse, `ConstraintFilter`'s connector/power checks evaluating
independently instead of on the same connector, no handling for overnight
(`closes < opens`) weekly hours, and a missing backward-compatibility test
for `PlannerConstraint`'s new persisted fields. Committed as `d2d3152`.

## Slice 8 — what was actually changed

Slice 8 delivered the stop-optimizer search, its supporting energy/geometry
helpers, and the first real `PlanTripUseCase` orchestrating the pipeline
stages Slices 1–7 already built, plus a route comparison UI. It is complete
for the implemented scope below, with the deferrals noted at the end.

- **`EVCore`** — `Polyline.nearestPoint(to:)` projects an arbitrary
  coordinate onto a polyline (vector projection in lat/lon space, clamped to
  segment endpoints), returning the projected coordinate, distance along the
  route, and distance from the route.
- **`EVDomain`** — `OptimizationProfile` (id/version/weights/normalization
  bounds per ADR-0011) with four shipped profiles (`fastest`/`cheapest`/
  `balanced`/`fewestStops`). `RouteEnergyProjector` projects state of charge
  across an arbitrary along-route interval (not just from the route's
  absolute start — the fix for the multi-stop defect below). `StopOptimizer`
  runs a label-correcting forward-DAG search over `(candidate, arrivalSoC
  bucket)` states, with a two-pass phantom-charger enforcement (a trusted-
  only search first; an `.uncertain` candidate is only ever included to
  determine *whether* a path exists at all, never to actually select it).
  `ChargingStopCandidate`/`ChargingStopPlan` (the latter deliberately omits
  `effectivePrice` — additive once Slice 9 builds `EffectivePrice`/`Money`).
  `PlanExplanation`/`PipelineStage`/`PlanExplanationBuilder`.
- **`EVApplication`** — `PlanTripUseCase` composes route energizing (the same
  pattern `PreviewRouteEnergyUseCase` established), a 5km/50km-default
  corridor query through Slice 7's `FindChargingStopCandidatesInCorridorUseCase`,
  and `StopOptimizer` across all four profiles for the primary route
  candidate — comparing profiles against multiple route alternatives
  together is deferred.
- **`EVFeaturePlanning`/`EVDesignSystem`/`EVAppComposition`** —
  `RouteComparisonModel` (generation-counter-cancelled, same pattern as
  `PlanningCanvasModel`/`ChargingStationsModel`), `RouteComparisonView`/
  `ProfilePicker`/`ChargingStopPlanRow`, a new compare-routes toolbar button
  on the planning canvas, `PlanTripComposer`, and full DE/EN localization.
- **Tests** — 324 package tests total across all modules, including profile-
  comparison, phantom-charger enforcement, explanation-completeness,
  zero-stop, and multi-stop fixtures; one new `EVPlannerUITests` case for the
  compare-routes button's disabled state.

### Codex review findings and fixes (two rounds)

A fresh review of the full slice found **4 High correctness bugs in the
search itself** (not stylistic issues) plus 4 Medium and 2 Low findings, all
fixed and confirmed by a second fresh review:

1. **High — multi-stop transitions re-consumed energy for the whole
   0→candidate span**, not just the distance actually driven since the
   previous stop, because the original `RouteEnergyProjector` API only ever
   projected from the route's absolute start. Fixed by adding a
   `stateOfCharge(from:to:...)` interval overload and using it for every
   transition and the destination-reachability check.
2. **High — stations reachable only after an earlier stop were excluded from
   the search entirely**, because candidates were filtered by an origin-only
   `feasible` flag before the search ran. Fixed by passing every candidate to
   the search regardless of that flag (which remains informational only) and
   re-checking real reachability per transition.
3. **High — the final driving leg (last stop → destination) had no cost**,
   biasing every profile toward whichever stop happened to be nearest the
   destination. Fixed by adding `finalLegDrivingCost` to the winning-path
   comparison.
4. **High — the fixed 80%-charge-target policy limits which departure SoC
   values the search explores** (accepted as a deliberate, now more
   explicitly documented scope decision — not an algorithmic fix this
   round; see ADR-0011's "Validation and deviations" section).

Medium fixes: removing `monetaryCost`/`providerPreference`/`amenityFit` from
the cost sum entirely (a shared neutral constant was still distorting
cross-profile comparisons through each profile's own different weight for
those terms); using the route's own summed segment distance as the
"destination" reference instead of a separately-recomputed polyline length
(a residual, documented risk remains: candidate positions and driving-cost
denominators still use polyline geometry); adding the missing multi-stop
test fixture that would have caught findings 1–2 directly; and mapping
`StopOptimizer`'s infeasibility facts to real localized UI strings instead of
displaying raw English domain text. A Low finding (SoC-bucket boundary at
exactly 100%) was also fixed; one Low finding (a `ChargingStationError` from
the corridor step falling into a generic, non-typed UI error case) was
accepted, not fixed, and remains a documented gap.

### Known limitations and explicit deferrals

- Every stop charges to a fixed 80% target; a route only feasible with more
  charging is reported infeasible (ADR-0011).
- Candidate along-route positions (`Polyline.nearestPoint`) and driving-cost
  denominators (`route.polyline.geometricLength`) remain in a different
  distance-measurement space than the destination/energy-projection walk
  (summed adapter `RouteSegment.distance`) — not expected to change stop
  selection for real MapKit routes, not proven equal.
- Only the primary route candidate is optimized; profile comparison across
  multiple route alternatives is deferred.
- `monetaryCost`/`providerPreference`/`amenityFit` remain excluded from the
  optimizer's cost sum until Slice 9/12 supply real data.
- The profile-comparison test proves `fastest`/`fewestStops` select fewer
  stops than a naive baseline, but does not make a genuine cross-profile
  comparative assertion (e.g. `cheapest` vs. `balanced`); real behavioral
  divergence there needs Slice 9/12's non-neutral cost terms to be
  meaningful to test.
- A `ChargingStationError` raised during `PlanTripUseCase`'s corridor step
  surfaces through `RouteComparisonModel` as a generic, non-typed failure
  state rather than the same typed/localized treatment `ChargingStationsModel`
  already gives that error type elsewhere.
- `TripPlanRevision` does not yet persist which `OptimizationProfile`
  produced a plan (ADR-0011's "frozen into the revision" requirement remains
  unbuilt — no slice yet persists a real trip plan with charging stops).

## Slice 9 — what was actually changed

Slice 9 delivered pricing and country-policy resolution and wired both into
the optimizer, closing ADR-0011's "frozen into the revision" gap along the
way. It is complete for the implemented scope below, with the deferrals
noted at the end.

- **`EVCore`** — `Money` (integer minor-unit storage, never `Double`;
  guarded same-currency arithmetic via crashing `+`/`-` operators for
  programmer-error call sites and throwing `adding(_:)`/`subtracting(_:)` for
  runtime-data call sites) and `CurrencyCode`.
- **`EVDomain` pricing types** — `TaxStatus`, `BlockingFeeSchedule`,
  `TariffComponents`, `PriceObservation`, `PersonalTariff`, `EffectivePrice`,
  `EffectivePriceSource` exactly per `03-DOMAIN-MODEL.md`'s "Pricing"
  sketch. `ChargingStopPlan.effectivePrice` is now populated (Slice 8
  deliberately omitted it pending this slice).
- **`EVDomain` provider-policy types** — `CountryChargingPolicy`,
  `RoamingConstraint`, `FallbackBehavior`, plus a `CountryChargingPolicy
  .globalDefault` static fallback (ISO 3166-1's reserved "ZZ" code,
  `.permissive` behavior) used when no country-specific policy is
  configured. `ProviderPreference`/`ExclusionRule`/`ExclusionScope` are
  reused from Slice 7, not redefined.
- **`EffectivePriceResolver`** (pure `EVDomain`) — resolves in ADR-0012's
  strict priority order (matching, currently-valid, organization-matched
  `PersonalTariff` by `priority`, then `PriceObservation`, else
  unresolved), gap-fills a partial tariff from an observation only when
  currencies agree, and constructs `EffectivePrice.range` only from real
  observed/tariff values found anywhere in the input — never a fabricated
  number, degrading to a degenerate range when genuinely no evidence exists.
- **`CountryPolicyResolver`** (pure `EVDomain`) — resolves per-station,
  never per-trip, per ADR-0013: a matching per-country policy, or the
  configured global default with a fact naming which fallback behavior
  applied.
- **`TripCostCalculator`** (pure `EVDomain`) — sums a plan's per-stop
  `EffectivePrice` into a trip total; never mixes currencies (a
  differently-denominated stop is excluded and flagged, not silently
  summed); a range-priced or fully-unresolved stop downgrades the total
  accordingly, never fabricating a point value.
- **`ReverseGeocodingPort`** (`EVApplication`) + `MKReverseGeocodingAdapter`
  (`EVMapKitAdapters`, `CLGeocoder`-backed, DTO-seam pattern) — resolves a
  station's `ISOCountryCode`. `01-MODULES.md` updated to name this port.
- **`ConstraintFilter`** — country-scoped exclusions are now genuinely
  active from *both* sources: `CountryChargingPolicy.excluded` and
  `PlannerConstraint`'s own pre-existing `.country`-scoped `exclusions`
  (Slice 7 left both inert; a review round found the first fix only
  activated the policy-owned list).
- **`StopOptimizer`** — `edgeCost` now includes real `monetaryCost` (from a
  resolved `EffectivePrice`, normalized against a new
  `OptimizationProfile.NormalizationBounds.maxMonetaryCost`) and
  `providerPreference` (from a resolved `CountryChargingPolicy.preferred`
  match) terms. A resolved price is only ever compared numerically against
  a deterministic reference currency (derived from the first along-route
  candidate with a resolved price, never from `Dictionary` iteration order);
  a different-currency price contributes a neutral 0.5, not 0 — 0 would
  make crossing currencies look artificially free, worse than the original
  cross-currency comparison bug it replaced.
- **Persistence** — `PersonalTariffRecord`/`CountryChargingPolicyRecord`
  (`SyncedStore`) and their repositories, matching `VehicleProfileRecord`'s
  flat-payload pattern. `TripPlanRevisionPayloadV2` (`schemaVersion = 2`)
  adds optional `route`/`optimizerResult`/`explanation`/`profile` fields;
  `TripPlanRevisionPayloadV1.migrated()` maps old records forward with all
  four `nil`. `TripPlanRevision` itself gained the same four optional
  fields (previously the payload encoded them but the mapper discarded them
  on read — a real gap, not just a persistence-schema exercise, since
  nothing could ever read a frozen plan back).
- **`PlanTripUseCase`** — resolves each corridor station's country and
  policy, resolves `EffectivePrice` per station (real tariffs, empty
  observations — see deferrals), passes both into `StopOptimizer`, computes
  `TripCostCalculator.total` per profile, and merges country/price/cost
  facts into each profile's `PlanExplanation`.
- **UI** — a new `MoneyFormatter` (`EVDesignSystem`); `ChargingStopPlanRow`
  shows each stop's price (point, range, or "unavailable");
  `RouteComparisonView` shows a total-cost summary per profile, correctly
  distinguishing a confident total, a partial total/range (currency
  conflict), and "unavailable."
- **Tests** — 369 package tests total, including tariff-organization
  matching, currency-mismatch gap-filling, range-evidence scoping,
  `validFrom` filtering (both for winning-observation selection and
  range-evidence scanning), country-border policy resolution, both
  country-scoped-exclusion paths, cross-currency optimizer scoring, and
  `TripPlanRevisionPayloadV1`→`V2` migration (including a real frozen-plan
  round-trip).

### Known limitations and explicit deferrals

- No live provider price source exists — GoingElectric supplies no price
  field (`06-API-CONTRACT.md`), so `PriceObservation` is fully built and
  tested against fixtures but never populated by a real adapter. Most
  `EffectivePrice` results rest on `PersonalTariff` data alone, as ADR-0012
  anticipated.
- No `EVFeatureSettings` UI exists for entering personal tariffs or country
  policies — Slice 9's core deliverable (per `08-IMPLEMENTATION-SLICES.md`)
  is the resolvers/calculator, not a Settings screen; both repositories are
  exercised directly by tests, the same way Slice 7 tested `ExclusionRule`
  before any UI could create one.
- Background/continuous `LocationPort` tracking remains a separate, still-
  unresolved open decision — unrelated to this slice's reverse-geocoding
  port, which resolves one coordinate per call, not a location stream.
- Coordinate-rounding for the reverse-geocoding cache (~1.1m precision)
  reduces, but does not eliminate, the risk of conflating two distinct
  stations that happen to be close together but administratively on
  opposite sides of a border.
- Only the selected/frozen plan's `OptimizationProfile` is meant to persist
  into a `TripPlanRevision`; no use case yet actually calls
  `TripPlanRepository.appendRevision` with a populated `TripPlanRevisionPayloadV2`
  in a real UI flow (no screen currently lets a user "select" one of the
  four compared profiles) — the persistence *mechanism* is built, tested,
  and correct, but its first real caller is unbuilt.

### Codex review findings and fixes (two rounds)

A fresh review found 3 High and 3 Medium findings, all fixed and confirmed
by a second fresh review (one Medium was only partially resolved by the
first fix and needed a second pass):

1. **High — `PersonalTariff`s were matched to a station by country and
   validity only, never by organization**, so a tariff for one operator
   could silently price an unrelated operator's station. Fixed by adding
   `candidateOrganizations` to `EffectivePriceResolver.resolve`, applied to
   both the winning-tariff selection and the range-evidence scan.
2. **High — `PlannerConstraint`'s own pre-existing `.country`-scoped
   exclusions (Slice 7) were still inert** even after `CountryPolicyResolver`
   shipped, because only the separate `CountryChargingPolicy`-owned
   exclusion list had been activated. Fixed by adding a `countries:` map to
   `ConstraintFilter.filter` and matching the constraint's own country-scoped
   entries against it.
3. **High — `StopOptimizer`'s `monetaryCost` term compared raw minor-unit
   numbers across different currencies** (e.g. CHF 10 vs. EUR 9 treated as
   directly comparable) with no exchange-rate model. Fixed with a
   deterministic reference currency and a neutral-uncertain fallback for a
   different-currency price — the first fix attempt used a neutral *zero*
   for this case, which a self-caught regression test proved was actively
   worse than the original bug (it made a foreign-currency station look
   free, biasing `cheapest` toward crossing currencies for no reason);
   corrected to the same 0.5 midpoint `providerPreference` already used for
   "no data recorded."
4. **Medium — a future-dated `PriceObservation` could still inflate a
   range's upper bound** even after a first fix stopped it from winning
   outright as the primary observation, because the range-evidence scan
   used the unfiltered observation list. Fixed by reusing the same
   `validFrom`-filtered list for both.
5. **Medium — reverse-geocoding coordinate rounding (~11m) could conflate
   two distinct stations across a border.** Tightened to ~1.1m; documented
   as reduced, not eliminated. (A second claimed defect in the same
   finding — that assigning `nil` through the cache dictionary's subscript
   removed the entry — was independently verified empirically to be false
   for this code's actual pattern: assigning a typed `Optional` variable,
   as opposed to a literal `nil`, correctly stores the nil value via
   Swift's implicit optional-wrapping.)
6. **Medium — `RouteComparisonView`'s range display didn't disclose a
   simultaneous currency conflict** (`TripCostCalculator.TripCost.range` and
   `.currencyConflict` are not mutually exclusive). Fixed with a new
   `routeComparison.totalCost.rangePartial` localized key.

## Slice 10 — what was actually changed

Slice 10 delivered `ActiveTripSession`, the trip/checkpoint persistence
port and its `PersistenceStore` implementation, four use cases
(start/checkpoint/resume/replan), and `EVFeatureTrip`'s first real screen.
It is complete for the implemented scope below, with the deferrals noted
at the end.

- **`EVDomain`** — `NavigationProgress` (in-memory-only value type; never a
  persisted field on its own). `ActiveTrip.rebound(toRevision:
  totalLegCount:)` resets `state` to `.driving(legIndex: 0)` and replaces
  `totalLegCount` with the NEW plan's leg count — a replan changes both
  which route is followed and how many legs it has, so both fields move
  together, never independently.
- **`ActiveTripSession`** (`EVApplication`, actor) — broadcasts one
  `Snapshot { trip, progress }` per mutation to every subscriber via a
  `[UUID: Continuation]`-backed multi-subscriber `AsyncStream`, so a
  subscriber never observes a trip paired with progress from a different
  update. `update(expecting:trip:progress:) throws(UpdateError)` gives the
  session itself the same optimistic-concurrency discipline the
  persistence layer has; a plain `update(trip:progress:)` remains for
  install-like flows with no prior expectation to check.
- **`ActiveTripTransitionRecording`** (`EVApplication` port) +
  `PersistenceStore` implementation (`EVPersistence`) — persists an
  `ActiveTrip` transition together with its `TripCheckpoint`, guarded by
  an optimistic-concurrency check. This went through eight Codex-review
  rounds (below) before landing on its final, honestly-documented
  contract: **not** one cross-store atomic transaction (`ActiveTripRecord`/
  `LocalStore` and `TripCheckpointRecord`/`SyncedStore` are different
  `ModelConfiguration`s); the trip saves first (this app's resume
  guarantee only needs `ActiveTripRecord` durable), then the checkpoint,
  each rolled back on its own failure so neither ever lingers as a
  pending, uncommitted change on the shared `ModelContext`; a caller
  retrying the identical call after its checkpoint save failed is
  recognized as safe via the checkpoint's own identity/content, not the
  trip's value, and checkpoint ids are globally unique across every plan.
  See "Codex review findings and fixes" below for the full history —
  worth reading in full before touching this method again.
- **Use cases** (`EVApplication`) — `StartNavigationUseCase` (requires a
  revision with both `optimizerResult` and `route`, computes
  `totalLegCount` as stop-count + 1), `RecordCheckpointUseCase` (validates
  the state transition, then records it), `ResumeActiveTripUseCase`
  (re-installs the persisted active trip into the session on launch — a
  no-op today, see deferrals), `ReplanFromCheckpointUseCase` (re-plans from
  the current position to the frozen route's destination, appends a new
  revision, and `rebound`s the trip onto it).
- **`EVFeatureTrip`** — first real content: `ActiveTripModel`
  (`@MainActor @Observable`, subscribes to the session via a `Task`
  cancelled from `deinit` — safe because `Task.cancel()` is nonisolated,
  unlike other actor-isolated calls from `deinit`), `ActiveTripView`, and
  `ActiveTripComposer`. `AppRootView`'s `TabView` composes it alongside
  `EVFeaturePlanning` as a sibling (per `02-DEPENDENCY-RULES.md`, neither
  feature module may import the other).
- **Tests** — 416 package tests total, including: `ActiveTripSession`
  multi-subscriber and optimistic-concurrency coverage; typed-error
  coverage for all four use cases; a genuine restart-simulation test
  (`ResumeActiveTripUseCaseRestartTests`, two independently-constructed
  `PersistenceContainerFactory` containers at the same on-disk files,
  mirroring Slice 3's `RestoreAfterRestartTests` bar); and 10 dedicated
  `ActiveTripTransitionRecordingTests` against a real `ModelContainer`
  (not fakes) — see the review history below for what each one proves.

### Known limitations and explicit deferrals

- **No production flow yet creates a `TripPlan` or persists an initial
  `TripPlanRevision`.** `StartNavigationUseCase` exists, is tested, and is
  wired in composition, but has no reachable UI trigger yet — no screen
  lets a user commit to one of `RouteComparisonView`'s four compared
  profiles and start navigating it. `ResumeActiveTripUseCase` IS called at
  every launch (`AppRootView.body`'s `.task`) and is fully correct, but
  harmlessly no-ops today since nothing has ever created an `.active`
  `TripPlan` for it to find.
- **`ActiveTripSession` is one instance per `WindowGroup` scene, not yet a
  genuine app-wide singleton.** A second window (iPad Stage Manager, or
  any macOS window before Slice 14's real workstation composition exists)
  gets its own session instance. The actor itself already supports
  multiple simultaneous subscribers correctly; what's missing is a
  single-shared-instance mechanism spanning scenes, which is exactly the
  app-lifecycle/multiwindow composition Slice 14 is scoped to build.
  Single-window iOS, this project's primary target, is unaffected.
- **`ReplanFromCheckpointUseCase` reconstructs only the destination**, from
  the frozen route's own polyline endpoint (not the original
  `RouteRequest.destination` `Waypoint`, since `TripPlanRevision` freezes
  the resulting `RouteCandidate`, not the request that produced it) — a
  provider-snapped route's final coordinate is expected to sit at or very
  close to the real destination for any real MapKit route, but this isn't
  proven identical in the general case. Intermediate waypoints
  (amenity/POI stops) from the original request are not reconstructed;
  replan goes from the current position straight to the destination.
- **No SwiftUI tab-bar accessibility identifiers.** Both content-level and
  `.tabItem`/`Label`-level `.accessibilityIdentifier` placements were
  empirically tried (real `xcodebuild test` runs, not just reasoning) and
  neither is reliably discoverable by XCUITest before a tab is selected —
  a known SwiftUI/`UITabBarController` platform limitation. Matching by
  visible label text would work but directly violates this project's
  "never string-match visible text" testing discipline
  (`07-TESTING-STRATEGY.md`), so no automated tab-switching UI test exists
  for this screen; coverage for the active-trip screen stays at the
  model/use-case level, which has no such limitation.

### Codex review findings and fixes (eight rounds)

`ActiveTripTransitionRecording`/`PersistenceStore.recordTransition` went
through the most review rounds of any method in this project to date. Kept
in full because the pattern — each fix closing one real gap while a fresh
review finds the NEXT one the fix didn't cover — is itself the useful
lesson, matching this project's "don't trust a fix that only makes sense in
the abstract" discipline (see the `check-imports.sh` history above).

**Round 1** (first implementation review) found 4 High findings across the
broader Slice 10 diff, not this method specifically: a concurrent-caller
race in trip+checkpoint persistence (no port existed yet to close it);
`totalLegCount`/`state` inconsistency on replan (fixed by `rebound`);
session trip/progress incoherence (fixed by `Snapshot`); `StartNavigationUseCase`
starting navigation without a real route (fixed by requiring `route != nil`
alongside `optimizerResult`).

**Round 2** found the fix for the first High finding — a single
`modelContext.save()` — was documented as one atomic cross-store
transaction when `ActiveTripRecord` (`LocalStore`) and `TripCheckpointRecord`
(`SyncedStore`) are different `ModelConfiguration`s with no such guarantee.
Fixed by splitting into two explicitly-ordered saves (trip first) with
honest documentation of exactly what is and isn't guaranteed if a crash
happens between them; also added `modelContext.rollback()` on the
checkpoint save's failure path, since a failed-but-not-rolled-back
checkpoint insert could otherwise linger as a pending change and be swept
into some later, unrelated save.

**Round 3** found that fix made the transition unrecoverable by retry: once
the trip save committed, the persisted trip no longer equaled
`expectingPrevious`, so a caller retrying after a checkpoint-save failure
was rejected as stale even though nothing had actually conflicted. Fixed
by also accepting `persistedPrevious == trip` as a valid precondition.

**Round 4** found that fix accepted too much: trip-VALUE equality alone
can't distinguish "the same caller retrying" from "a different, genuinely
concurrent caller that independently computed an equal target trip but
built its own distinct checkpoint" — letting two checkpoints record one
logical transition. Fixed by using the checkpoint, not the trip, as the
retry's identity token: comparing against "the plan's most-recently-
recorded checkpoint" (by `recordedAt`).

**Round 5** found the trip's own save had no rollback-on-failure (only the
checkpoint save did), which made the round-4 retry-identity check unsound:
a failed-but-not-rolled-back trip mutation is indistinguishable from a
durably committed one to a `fetch`. Fixed by giving the trip save the same
rollback treatment via a new `updateOrInsertTripRecordAndSave` helper.

**Round 6** found two more issues in the round-4 fix: (1) picking "the
latest checkpoint" by sorting on a caller-supplied, non-monotonic
`recordedAt` timestamp could select the WRONG checkpoint, hiding a genuine
conflict; (2) `checkpoint` was never validated to actually describe
`trip` (matching plan/active-trip/revision/state), so a caller bug could
persist an internally incoherent pair. Fixed by dropping "latest" entirely
in favor of scanning every checkpoint recorded for the plan by content,
and adding an upfront coherence guard before any fetch or mutation runs.

**Round 7** found the round-6 fix's checkpoint-id uniqueness check had
narrowed from a global lookup to one scoped to the target plan, so an id
reused across two DIFFERENT plans went undetected; and found a doc
overclaim ("a later fetch can only ever observe genuinely durable state")
that was true only for what this method itself touches, not the whole
shared `ModelContext` (other `PersistenceStore` methods don't have the
same rollback discipline). Fixed the id-uniqueness regression with a
separate, unscoped-by-plan lookup; narrowed the doc comment to what is
actually guaranteed. Round 7 also identified, and this session deliberately
did **not** further "fix" but instead documented as an accepted
limitation: if the ORIGINAL caller's checkpoint save is specifically what
fails, and a second, genuinely independent caller races in with an equal
target and expectation but its own different checkpoint, that second
caller's checkpoint has nothing to conflict with yet and is accepted — the
original caller's retry then correctly loses to it. This never corrupts or
duplicates data (exactly one checkpoint lands; the loser gets a clear,
catchable error), and fully closing it would need a persisted per-attempt
idempotency token independent of the checkpoint's own content — a
materially bigger mechanism than this slice's actual call graph
justifies, since `PersistenceStore` has exactly one real caller path today
(the single `@MainActor`-serialized `ActiveTripModel`).

**Round 8** (final) found no Critical, High, or Medium findings against
the round-7 fix — confirmed the id-uniqueness fix, the accepted
limitation's accuracy, and doc consistency; one Low wording imprecision
(the port's doc comment said "the most recent checkpoint" where the real
mechanism is "a global id lookup plus a plan-scoped content scan") was
fixed. Explicitly stated the method as ready to commit.

Every round's fix has a corresponding regression test in
`ActiveTripTransitionRecordingTests.swift`, and every one of those tests
was manually verified to fail without its fix and pass with it (by
temporarily reverting the relevant guard, running the test, and restoring
it) before being counted as meaningful — not merely trusted because it
was green once.

## Map-first UI refactor — what was actually changed (2026-08-09)

This refactor implements `docs/ui/UI_VISION.md`'s map-first structure. The code,
tests, and project/package settings described here are present in the working
tree and fully verified, but **not committed yet**; no commit hash exists to
record.

Two independent, read-only Codex reviews ran against this diff. The first found
21 findings (8 High/12 Medium/1 Low); all were fixed or, where genuinely
infeasible without touching domain/persistence code, turned into an honest
error/empty state rather than a silent no-op (see "Known limitations" below for
what remains a documented, deliberate gap). A second, freshly-started Codex
instance then re-reviewed the full diff from scratch and found 4 further High
and 5 further Medium findings — all fixed; see "Second review pass" below for
what those were and how each was addressed.

- **Architecture and platform floor** — ADR-0025 raises the package/project
  floor to iOS/iPadOS 26 and macOS 26 and permits direct Liquid Glass usage.
  ADR-0026 records the generic no-tab-bar map/sheet shell and ADR-0027 records
  the one-shot current-origin location boundary. The reverse-geocoding adapter
  now uses `MKReverseGeocodingRequest`; obsolete compatibility shims for the
  former iOS 18 floor were removed from `MapKitGeometry.swift` and
  `MKLocalSearchPlaceSearchSource.swift`.
- **Application/adapter infrastructure** —
  `EVApplication/Ports/LocationPort.swift` exposes only
  `currentCoordinate()`, with `LocationError` as the adapter-facing failure
  vocabulary. `EVMapKitAdapters/CoreLocationAdapter.swift` reads the first
  valid value from `CLLocationUpdate.liveUpdates()` and stops; this is not a
  live position stream. `PersistPlannedTripUseCase.swift` is the first use case
  to create a `TripPlan`: it persists the initial revision and transitions the
  plan from `.draft` to `.planned` so `StartNavigationUseCase` can consume it.
- **Design system** — `EVDesignSystem/Shell/EVMapSheetShell.swift` is generic
  over map and sheet content and remains `EVDomain`-free. Compact width uses a
  persistent, non-dismissible detented sheet; regular-width iPad and macOS use
  a leading Glass column. New Glass/search/map/action/summary/metric/disclosure/
  unavailable components, motion and radius tokens, six redundant-cue marker
  colors, and Shell/Profile/Library/Navigation accessibility-ID namespaces are
  inventoried in `docs/ui/UI_COMPONENTS.md`.
- **Planning and navigation** — `EVFeaturePlanning/Models/MapShellModel.swift`
  owns the browsing/searching/route-preview/route-edit/station-detail state,
  selected detent, camera region, and debounced viewport station search.
  `Views/Map/` renders routes plus six station categories distinguished by
  shape, SF Symbol, and color together; `Views/Sheet/` contains the browse,
  search, route summary, route editing, and station detail surfaces; and
  `Views/Rows/VehicleCompactRow.swift` provides the compact vehicle projection.
  `EVFeatureTrip/Views/NavigationSheetView.swift` replaces the deleted full
  active-trip screen. It intentionally has no next-maneuver field because
  `NavigationProgress` and the current ports contain no turn-by-turn data.
- **Profile and library** — the former placeholder targets are now real.
  `EVFeatureSettings/Models/ProfileModel.swift` and
  `Views/ProfileSheetView.swift` expose vehicles, existing tariff/country-policy
  data, Saved Routes, and honest unavailable Navigation/Places/History sections.
  `EVFeatureLibrary/Models/SavedRoutesModel.swift`, `SavedRoutesView.swift`, and
  `SavedRouteRow.swift` expose persisted plans. Both modules have DE/EN resources
  and dedicated test targets. `ProfileComposer.swift` and
  `SavedRoutesComposer.swift` use the same one-`PersistenceStore`, every-port
  pattern as the existing composers; Saved Routes shares the composition root's
  `ActiveTripSession` with active navigation.
- **Composition** — `EVAppComposition/AppRootView.swift` no longer constructs a
  `TabView`. It supplies `PlanningMapLayer` and stage-/active-trip-selected sheet
  content to `EVMapSheetShell`; `AppConfiguration` now also injects
  `LocationPort`. Profile is presented from inside the persistent shell sheet's
  content because a second sibling `.sheet()` on the already-sheet-presenting
  shell did not reliably appear.
- **Removed UI** — the form-based planning canvas, destination/vehicle/action/
  itinerary/route-map/station-list/detail/route-comparison/profile-picker views,
  the old `ActiveTripView`, and their three obsolete preview files were deleted.
  `ChargingStationRow.swift` became `ChargingStationSharedHelpers.swift`; the row
  itself is gone and the file retains only `ChargingStationConfidenceBadge`, the
  `ChargingDataAgePolicy.Disclosure` bridge, and `ConnectorType.localizedName`.
- **UI test** — `EVPlannerUITests/EVPlannerUITests.swift` now verifies
  `Shell.map`, `Shell.sheetContainer`, `Shell.searchField`, and
  `Shell.profileButton`, then taps Profile and verifies `Profile.container`.
  It uses `EVAccessibilityID` rather than localized visible text and does not
  require live MapKit search.

### Accessibility and SwiftUI integration findings

A live UI-test accessibility-tree dump exposed three integration bugs, all fixed
before verification. A composite SwiftUI view carrying an identifier can collapse
its descendants' identifiers unless it is also an accessibility container;
`EVMapSheetShell` and `EVSearchField` now use
`.accessibilityElement(children: .contain)`. `EVMapControlButton` originally had
no identifier parameter and inherited its container's identity; it now takes and
publishes its own identifier. Finally, the profile sheet had to be nested inside
the shell's already-presented sheet content because chaining a second sibling
`.sheet()` onto the shell did not reliably present it. The reusable guidance is
recorded in `docs/ui/UI_COMPONENTS.md`.

### Second review pass — a fresh Codex instance's findings and fixes

Run independently of the first review's context (a new Codex session, told to
re-derive the diff's scope from `git status`/`git diff` itself rather than
trust the first review's list). Every finding below was fixed in
`AppRootView.swift` and the models/views it composes unless noted otherwise:

- **High** — `ActiveTripModel.State.failed` had no way back to planning; any
  `start(planID:)`/`resume()` failure left `NavigationSheetView` permanently
  stuck. Fixed with `ActiveTripModel.clearFailure()` (resets to
  `.noActiveTrip`) wired to the error view's action button.
- **High** — the map's route/polyline came from `planningModel.plan()`'s quick
  energy preview, a MapKit call independent of `routeComparisonModel.plan(...)`
  (the full plan Save/Go actually acts on); nothing guaranteed the two agreed.
  Fixed: once the full plan loads, its selected profile's actual
  `RouteCandidate` becomes the highlighted/drawn route, added to the map's
  route list if the preview's alternatives didn't already include it.
- **High** — changing the selected vehicle mid-edit (e.g. from Profile) never
  invalidated or replanned the current request/result, so charging stops,
  costs, and the reserve constraint could belong to a different vehicle than
  the one shown. First fix attempt (gating the replan behind the same
  `newValue != profileModel.selectedVehicleID` guard used to stop the
  `profileModel`↔`planningModel` ID sync from ping-ponging) was itself broken
  and caught by a post-session stop-hook Codex check: when the change
  originates in `profileModel` — the real-world path, since that is where the
  vehicle picker lives — the mirrored assignment to `planningModel
  .selectedVehicleID` makes the two IDs already equal by the time that
  guard is evaluated, so it returns early and `planFullTrip()` never actually
  ran for a Profile-initiated vehicle change. Fixed by comparing each
  `onChange` against `currentRouteRequest.vehicleProfileID` instead of
  against the other model's already-synced value; `planFullTrip()` updates
  `currentRouteRequest` synchronously, so the mirrored `onChange` it also
  triggers sees the new vehicle already matches and does not plan twice.
- **High** — "Go"/"Save" had no in-flight guard; a rapid double tap could
  persist and start two separate `TripPlan`s. Fixed with an
  `isPersistingRoute` guard flag disabling both actions for the duration of
  the persist call.
- **Medium** — the saved-route "open" action silently dismissed Profile
  without loading anything, despite advertising an open action via its label
  and VoiceOver hint. Reconstructing the original planning state is not
  feasible without persisting the original `RouteRequest` (a domain/
  persistence change out of this refactor's scope, per `TripPlanRevision`'s
  current fields) — fixed by replacing the silent dismiss with an honest,
  explicit "not available yet, use Start or Delete" message via the existing
  `actionErrorMessage` alert, matching this refactor's established
  "never present a working-looking control that silently does nothing"
  precedent (`onAddToRoute`/`onShare`).
- **Medium** — closing a station's detail card always returned the shell to
  `.browsing`, discarding route-preview/route-edit context even though the
  underlying plan was untouched. Fixed: `MapShellModel` now remembers the
  stage/detent active before `showStationDetail(_:)` and
  `dismissStationDetail()` restores it.
- **Medium** — the recenter button's location failure was discarded via
  `try?` with no feedback. Fixed: `refreshCurrentLocation(notifyOnFailure:)`
  surfaces `LocationError` via `actionErrorMessage` when explicitly triggered
  by the recenter tap (the silent bootstrap call at launch stays silent
  on purpose — an alert before the user has done anything would be intrusive).
- **Medium** (×2, recurrence of the same bug class as the first review's
  finding #13) — `PlanningMapLayer` and `ProfileSheetView`'s `Section` views
  applied their own accessibility identifiers without
  `.accessibilityElement(children: .contain)`, which can collapse child
  identifiers into the parent's. Fixed in both.

### Verification

- `scripts/check-imports.sh`: **OK** — framework imports, production target
  dependencies, and feature MapKit API scope all pass.
- `swift test -Xswiftc -warnings-as-errors`: **433 tests passed** (429 plus 4
  new tests covering `ActiveTripModel.clearFailure()` and
  `MapShellModel.dismissStationDetail()`).
- `scripts/verify.sh`: run three times after the second review's fixes, **exit
  0 every time**; both the iOS Simulator and macOS `xcodebuild test`
  destinations succeeded each run (with the existing macOS UI-test execution
  skip described later in this file).

### Known limitations and explicit deferrals

- `docs/ui/PREVIEW_MATRIX.md` tracks per-view preview/screenshot coverage.
  Every feature view now has a `#Preview` (Light/Dark, `.accessibility3` on
  several), and three golden-path screenshots exist
  (`docs/ui/screenshots/`); the matrix's own remaining checklist (iPad visual
  passes, DE screenshots, a few loading/error-state previews) is explicit
  about what's still open.
- Optimization-profile switching (`fastest`/`cheapest`/`balanced`/
  `fewestStops`) has no control in the new shell. `RouteSummarySheetView` shows
  only the currently selected result, and the deleted `ProfilePicker`/
  `RouteComparisonView` behavior has not been replaced.
- `RouteSummarySheetView` no longer distinguishes the simultaneous
  range-plus-currency-conflict case in its cost copy as the deleted comparison
  view did.
- The localization catalogs still contain keys associated with deleted charging
  station list/row UI (including `chargingStation.row.*`,
  `chargingStation.list.*`, and list-state copy). Some may now be orphaned; they
  were noted, not removed, because localization cleanup was outside this
  documentation-only pass.
- `BrowseSheetView` now gives quick destinations and recent destinations real
  structured sections, but no repository/use case exists to populate them.
  Home, Work, Favorites, and recents therefore show explicit unset/empty rows
  rather than fabricated interactive data.
- There is no use case to insert an arbitrary map-selected station into an
  already-planned route. The current station action returns to the prior stage
  rather than pretending to mutate the plan.
- There is no use case to load a saved plan's frozen revision back into live
  `PlanningCanvasModel`/`RouteComparisonModel` state, and `TripPlanRevision`
  does not persist the original `RouteRequest` needed to rebuild one. The
  saved-route "open" action now says so explicitly instead of silently
  dismissing (see "Second review pass" above).
- The navigation sheet cannot show a next maneuver until turn-by-turn data and a
  supporting port exist. The map now delegates user-location presentation and
  recentering to MapKit's native `UserAnnotation` and `MapUserLocationButton`.

## UI-correction pass against `UI_VISION.md` — what was actually changed (2026-08-09)

This pass addressed ten concrete mismatches between the shipped map-first UI and
`docs/ui/UI_VISION.md`:

1. **Native regular-width shell.** `EVMapSheetShell` changed from generic `map`
   and `sheet` slots to `sidebar`, `map`, and `inspector`, with an
   `isInspectorPresented` binding. Compact iPhone still uses the persistent
   bottom sheet and chooses inspector or sidebar content there. Regular-width
   iPad and macOS now use `NavigationSplitView` with a 280/340/420-point
   min/ideal/max sidebar and a native trailing inspector, replacing the fixed
   380-point Glass column (ADR-0028).
2. **Profile placement.** The profile control no longer occupies
   `EVSearchField`. It is a floating Glass map button on compact width and a
   dedicated sidebar row on regular-width iPad/macOS.
3. **Map appearance control.** `EVMapControlMenu` independently selects Standard
   or Hybrid rendering and toggles traffic. Both directions are synchronized
   live with `ProfileModel.preferences.map`, and map-control changes are saved
   through `UserPreferencesRepository`.
4. **Native location/map chrome.** `PlanningMapLayer` uses `UserAnnotation()` and
   supplies `MapUserLocationButton`, `MapCompass`, and `MapScaleView` through
   `.mapControls`; the former custom current-location annotation/recenter chrome
   is gone.
5. **Viewport station discovery.** `MapShellModel.viewportChanged(to:)` always
   requests `connectors: []`, so every station in the supported viewport is
   considered rather than only connectors matching the selected vehicle. Its
   computed radius caps at 100 km and exposes `isViewportTooLarge`; browsing
   shows a zoom-in hint instead of silently issuing no search.
6. **Real start-screen structure.** `BrowseSheetView` now shows Home, Work,
   Favorites, recent destinations, and saved routes beneath the search field.
   `EVPlaceRow` renders the place entries. The composition root fills the generic
   saved-routes slot with the real `SavedRoutesView`; the place/history rows show
   explicit unset states because no repository exists for them yet.
7. **Navigable Profile information architecture.** `ProfileSheetView` is a
   `NavigationStack` index leading to separate Vehicles, Charging & Tariffs,
   Navigation, Saved Routes, Saved Places, and App Settings destinations. Saved
   Places is an honest empty state. App Settings edits the map defaults and shows
   the bundle version, system language/unit behavior, and data attribution.
8. **One persisted preferences aggregate.** `UserPreferences` contains
   `NavigationPreferences` and `MapPreferences`; `PersistenceStore` implements
   `UserPreferencesRepository`. `UserPreferencesRecord` is registered in the
   `SyncedStore` schema and uses one fixed singleton UUID. If no row exists,
   `fetchPreferences()` returns `UserPreferences()` as the true first-launch
   value (ADR-0029).
9. **Routing-backed avoidance settings.** The Navigation screen edits the default
   optimization profile, minimum state of charge, minimum charger power,
   toll avoidance, and highway avoidance. The two avoidance flags flow from
   `RouteRequest` through `MapKitDirectionsAdapter`/`RouteQuery` to
   `MKDirections.Request.tollPreference` and `.highwayPreference`. There is no
   ferry toggle because the installed MapKit SDK exposes no ferry-avoidance API.
   `RouteRequest` is not encoded by an `EVPersistence` record, so adding these
   request fields did not require a persisted payload-schema version bump.
10. **Global planning constraints.** `AppRootView.planFullTrip()` now builds
    `PlannerConstraint.reserve` from
    `NavigationPreferences.minimumStateOfCharge` and
    `minimumStationPower` from the same global preferences value. This is an
    intentional behavior change: the global Navigation setting supersedes
    `VehicleProfile.defaultReserve` for newly planned routes.

### Verification

The implementation pass had already produced these results; this documentation
pass did not rerun them:

- `swift build --package-path Packages/EVPlannerKit -Xswiftc -warnings-as-errors`:
  clean.
- `swift test --package-path Packages/EVPlannerKit -Xswiftc -warnings-as-errors`:
  **all tests passed**.
- `./scripts/check-imports.sh`: **OK**, no violations.
- macOS Debug `xcodebuild` for scheme `EVPlanner` with code signing disabled:
  **BUILD SUCCEEDED**.
- iPhone 17 Pro Simulator Debug `xcodebuild` for scheme `EVPlanner` with code
  signing disabled: **BUILD SUCCEEDED**.

### Known limitations and explicit deferrals

- Home, Work, Favorites, and recent destinations still have no persistence or
  history repository. Their rows deliberately show honest unset/empty states;
  only the saved-routes section is backed by real data.
- Ferry avoidance is not offered because `MKDirections.Request` has no
  ferry-avoidance API in the installed MapKit SDK.
- Opening a saved route into the complete editing flow remains unavailable.
  `TripPlanRevision` still does not persist the original `RouteRequest` needed
  to rebuild the live planning models; Start and Delete remain available.
- There is no "abgeschlossene Fahrten" history. The domain layer has no
  trip-completion or archive concept to persist or present yet.
- The preview matrix records dedicated preview gaps for `EVPlaceRow`,
  `EVMapControlMenu`, the pushed Profile destinations, and macOS visual checks.

### Real on-device verification and one empirically-found-and-fixed bug

Beyond the four checks above, this pass additionally ran `scripts/verify.sh`
four times end-to-end (one hit a known pre-existing SwiftData SIGSEGV flake
under `swift test`'s parallel execution, already documented in
`CloudKitSchemaLintTests.swift`'s own comment; the other three, including the
final run against the exact commit-ready tree, were fully green on both
destinations) and captured a real screenshot matrix on a booted iPhone 17 Pro
Simulator (not `#Preview` canvases) at `docs/ui/screenshots/`, documented in
`docs/ui/PREVIEW_MATRIX.md`'s new "Live on-device screenshot matrix" section.

That on-device run caught a real bug the type-checker and unit tests could
not: the floating profile button's actual hit-testable frame shrank to the
SF Symbol glyph's own ~21×21pt size instead of the intended 44×44pt target
when placed inside a conditionally-rendered `.overlay`, so
`EVPlannerUITests.testProfileButtonOpensProfileSheet` failed on-device (tap
landed, but the button's action never fired) even though the identical code
type-checked and the button's identifier resolved correctly in the
accessibility tree. Fixed in `EVDesignSystem/Controls/EVMapControlButton.swift`
by re-pinning `.frame(width: 44, height: 44).contentShape(.rect)` on the
component's outer body, not only its inner `Image` — re-verified with a
standalone `xcodebuild test -only-testing:` run before and after the fix, then
covered again by the full suite.

No macOS screenshot exists: automated window capture (`screencapture`/
`osascript`) needs Screen Recording/Accessibility permission this environment
cannot grant non-interactively, and `scripts/verify.sh` itself already skips
`EVPlannerUITests` execution on `platform=macOS` for the same class of
sandboxing reason. The regular-width `NavigationSplitView`/`.inspector` layout
is verified by a clean macOS build plus code review (ADR-0028) only — a real,
documented gap, not an oversight.

### Independent Codex review and its resolution

A fresh, context-free Codex instance reviewed this pass read-only against
`CLAUDE.md` and the ten corrections above, and separately judged fulfillment
of the vision itself ("Largely" — see the review's own verdict for detail).
Six findings; every Critical/High was fixed, plus the two cheapest Medium/Low
ones:

- **High, fixed** — `MapShellModel.viewportChanged(to:)` stopped searching
  entirely once the computed radius exceeded its 100 km cap, so a
  zoomed-far-out viewport showed only stale markers from a smaller previous
  viewport rather than any real stations for its (admittedly incomplete)
  area. Now always searches at the capped radius; `isViewportTooLarge`
  still flags the incompleteness for the "zoom in" hint.
- **High, fixed** — `PlanningCanvasModel.plan()` (the quick, map-only energy
  preview triggered by `AppRootView.destinationSelected(_:)`) built its own
  `RouteRequest`/`reserve` independently of `AppRootView.planFullTrip()`,
  silently ignoring saved `avoidsTolls`/`avoidsHighways`/`minimumStateOfCharge`
  — exactly the "the two never silently describe different trips" bug class
  a prior slice's review already fixed once, reintroduced by this pass's new
  preference fields not being threaded into the older method. `plan(...)`
  now takes `avoidsTolls`/`avoidsHighways`/`reserve` parameters; the one call
  site passes the same `NavigationPreferences` values `planFullTrip()` uses.
- **Medium, fixed** — the default optimization profile only re-synced to
  `RouteComparisonModel` once, when `ProfileModel.state` first became
  `.loaded`; editing and saving a new default later in the same session had
  no effect until relaunch. A dedicated
  `.onChange(of: profileModel.preferences.navigation.defaultOptimizationProfileID)`
  watcher replaces that one-shot check, mirroring the live map-preferences
  sync already in the same file.
- **Low, fixed** — `UserPreferences.swift`'s own doc comment claimed the UI
  shows an explanatory note for the unsupported ferry-avoidance control; no
  such note exists (the control is simply omitted, matching the established
  `StationDetailSheetView.onAddToRoute` precedent). Comment corrected to
  describe what is actually built.
- **Medium, deferred** — route-request/`PlannerConstraint` construction lives
  directly in `AppRootView.planFullTrip()` (a SwiftUI view's method) rather
  than an `EVApplication` use case. This is a pre-existing pattern from
  before this pass (this method already built `PlannerConstraint` inline,
  from `vehicle.defaultReserve`, prior to this pass's changes) and
  `02-DEPENDENCY-RULES.md` itself frames this class of finding as "a design
  smell to flag in review," not an automatic blocking violation. Extracting
  a proper use case is real, worthwhile follow-up work, but is a larger
  refactor than fits this pass's declared scope — left for a future slice
  rather than rushed here.
- **Medium, deferred** — `SavedRouteRow`'s entire row is always an enabled
  `Button(action: onOpen)`, and every wired `onOpen` callback in this app
  today only shows `app.error.savedRouteOpenUnavailable`. This is
  pre-existing behavior from before this pass (a prior slice's review
  explicitly chose an actionable error over a silent no-op, matching the
  "Add to Route"/"Share" precedent) — this pass only added a second entry
  point (`BrowseSheetView`'s saved-routes section) to the same existing
  component and behavior, it did not introduce it. A more honest
  disabled/informational presentation would be a reasonable follow-up but is
  a `EVFeatureLibrary` component change outside this pass's declared scope.

All fixes re-verified: 442 tests pass (440 before this review pass, plus two
new `PlanningCanvasModelTests` cases covering the avoidance/reserve threading
and one `MapShellModelTests` case updated for the capped-but-still-searching
behavior), `check-imports.sh` clean, both `xcodebuild` destinations
`BUILD SUCCEEDED`. One of the fixes (the `defaultOptimizationProfileID`
watcher) pushed `AppRootView.body`'s single modifier chain past a SwiftUI
type-checker limit ("unable to type-check this expression in reasonable
time"); resolved by splitting `body` into `body` plus a `shellWithCoreSync`
computed property — a mechanical split with no behavior change, not a
redesign.

### Stop-gate finding: duplicate `UserPreferencesRecord` rows across a future CloudKit merge

After the commit above, an automated Codex stop-time review (this project's
`stop-review-gate-hook.mjs`, distinct from the interactive review already
described) blocked the session on one more finding: `UserPreferencesRecord.id`
has no uniqueness constraint — required, since no entity in this schema may
declare one (ADR-0005, CloudKit does not support them) — so nothing at the
storage layer stops two devices, each offline, from independently inserting
their own row with `id == singletonID` before either has seen the other.
CloudKit identifies records by their own internal `recordName`, not by this
`id` field, so a merge would leave both rows present locally rather than
silently unifying them; `fetchPreferences()`/`save()` then picked whichever
row `FetchDescriptor`'s unspecified ordering returned first, which could
make settings appear to non-deterministically "oscillate" after a sync.

Not reachable today — `PersistenceContainerFactory` still configures
`cloudKitDatabase: .none` for both stores (no paid Apple Developer Program
membership yet), and `PersistenceStore` is a `@ModelActor`, so two concurrent
local `save()` calls on one device are already serialized and cannot race
each other into two rows. But the finding is correct that nothing prevents
it once CloudKit is actually turned on, and ADR-0029 explicitly named this as
future work rather than building it — fixed now rather than deferred again,
since the reconciliation itself is cheap and self-contained.

Fix: `UserPreferencesRecord` gained an `updatedAt: Date` column (record-level
bookkeeping, not a domain-visible `UserPreferences` field — set directly via
`Date()` in `makeRecord(from:)`/`update(from:)`, not threaded through
`ClockProviding`, since no domain logic needs to reason about it). Both
`fetchPreferences()` and `save()` now route through a new
`reconcileDuplicateUserPreferences(_:)` on `PersistenceStore`: if more than
one row claims `singletonID`, it keeps the most recently updated one, deletes
the rest, and persists that deletion immediately — deterministic self-healing
on the very next access, not a fix that depends on when someone notices.
Verified against the actual scenario, not just in the abstract: two new
`UserPreferencesRoundtripTests` cases insert two rows with the same
`singletonID` directly into a raw `ModelContext` (mimicking what a CloudKit
merge would hand SwiftData) and assert both that the newer row's value wins
and that only one row remains afterward — one exercising the read path, one
the write path.

### Second stop-gate round: the tie-break itself was still order-dependent

A second automated stop-time review caught that the fix above was
incomplete: `records.max(by: { $0.updatedAt < $1.updatedAt })` only breaks a
tie by *array position* when two rows share the exact same `updatedAt`
(plausible — seconds-resolution clocks, or near-simultaneous writes), which
silently reintroduces the same `fetch()`-ordering dependency the whole fix
existed to remove. `reconcileDuplicateUserPreferences(_:)` now finds every
row tied for the newest `updatedAt`, then breaks that tie by comparing each
tied row's encoded payload as a `base64EncodedString()` — a fixed,
content-derived total ordering, not a position-derived one: the same set of
duplicate rows always resolves to the same canonical winner regardless of
what order `fetch()` returns them in. Which literal row wins a genuine tie
is still an arbitrary rule (as any last-writer-wins policy is, at the actual
moment of a tie), but it is now the *same* arbitrary rule every time.

Verified with a test that inserts the identical pair of tied-timestamp
duplicate rows into two otherwise-identical stores in opposite insertion
order and asserts both resolve to the same winner — not just that
reconciliation runs without crashing, but that it is actually
order-independent, which is the property being fixed. Re-verified: 445 tests
pass (444 before this fix), both `xcodebuild` destinations `BUILD SUCCEEDED`,
`check-imports.sh` clean, `scripts/verify.sh` green on both destinations
(one retry needed after hitting the same documented pre-existing SwiftData
SIGSEGV flake noted earlier in this log).

### Third stop-gate round: the tie-break still wasn't a total ordering

A third automated stop-time review found the payload-only tiebreak above was
itself incomplete: two rows can also differ in `schemaVersion`, which that
comparison ignored entirely. An equal-`updatedAt`, equal-`payload`,
different-`schemaVersion` pair still fell through to `max(by:)`'s
array-position behavior — and worse, an unsupported-schema-version row could
win that arbitrary pick, deleting the one decodable duplicate *before*
`toDomain()` ever got a chance to throw on the survivor. Schema validity is
now the ordering's first criterion, not just another dimension folded in
alongside the others (`UserPreferencesRecord.isPreferred(over:)`): a row
with the current, decodable schema version always beats one that isn't,
regardless of which is newer; only among rows tied on schema validity does
`updatedAt` decide, and only among rows tied on both does the payload
tiebreak apply. (If every duplicate shares the same non-current schema
version, the eventual `toDomain()` throw is expected, existing behavior for
a genuinely corrupted store — matches every other record's
`unknownSchemaVersion` handling — not something reconciliation itself needs
to fix.)

Verified with the literal scenario from the finding: identical payloads,
differing schema versions (current vs. current + 1), inserted in both
orders into two otherwise-identical stores — both resolve to the
current-schema row without throwing. Re-verified: 446 tests pass (445 before
this fix), both `xcodebuild` destinations `BUILD SUCCEEDED`,
`check-imports.sh` clean, `scripts/verify.sh` green on both destinations.
(Correction: this round's own doc comment and test claimed the
schema-mismatched duplicate is also deleted, leaving one row — the fourth
round below found that claim was itself unsafe and changed the behavior;
see there for what actually ships.)

### Fourth stop-gate round: schema-first deletion could destroy a newer app version's data on rollback

A fourth automated stop-time review found the third round's fix traded one
bug for a more serious one: `isPreferred(over:)` correctly chose to *read*
the current-schema row over a schema-mismatched one, but reconciliation then
went on to *delete* every non-canonical row regardless — including the
schema-mismatched one. A row this build cannot decode is not necessarily
corrupt; it can equally be legitimate, *newer* data written by a newer app
version, made visible to this older build by an app rollback or a
still-upgrading multi-device fleet (imagine device A already upgraded and
already wrote a newer-schema row; device B is still on the old build and
merely opens Profile — under the third round's logic, device B would
silently and permanently delete device A's row the moment it read
preferences at all). The added test from that round only covered a tied
timestamp, not this actual data-loss path.

Fixed by separating two questions that had been conflated: *which row can
this build read* (prefer current-schema, as before) versus *which rows is it
safe to delete* (only ever rows sharing this build's own current schema
version — a schema-mismatched row is now never deleted, by any code path).
`reconcileDuplicateUserPreferences(_:)` returns a new
`ReconciliationResult` (`.canonical`, `.noRowsExist`,
`.onlyUndecodableRowsExist`) instead of an optional, and the two callers
react differently on purpose: `fetchPreferences()` throws
`PersistenceError.unknownSchemaVersion` when only unreadable rows exist
(matches every other record's "fail loudly rather than silently misread"
contract — silently returning `UserPreferences()` defaults there would hide
that real data exists), while `save()` still succeeds by inserting this
build's own row *alongside* the untouched foreign one rather than refusing
to save just because an unrelated, unreadable row happens to be present.

Verified with the two scenarios that actually matter here, not just that
nothing crashes: a current-schema and a schema-mismatched row both present
(regardless of insertion order) resolve `fetchPreferences()` to the
current-schema value and leave *both* rows on disk afterward; and a store
containing *only* a schema-mismatched row makes `fetchPreferences()` throw
while `save()` still succeeds and leaves the foreign row untouched next to
the newly-inserted one. Re-verified: 447 tests pass (446 before this fix),
both `xcodebuild` destinations `BUILD SUCCEEDED`, `check-imports.sh` clean,
`scripts/verify.sh` green on both destinations.

## `scripts/check-imports.sh` — what it does and why it looks like this

Three checks, run in order, all failures accumulate into one exit code:

1. **Forbidden system-framework imports per module** — enforces
   `docs/Architecture/02-DEPENDENCY-RULES.md`'s "may import" column for
   frameworks SPM itself cannot restrict (SwiftUI, UIKit, AppKit, MapKit,
   CoreLocation, SwiftData, CarPlay, FoundationModels). Regex is anchored
   at true line-start (`^[[:space:]]*(attrs)?import ...`), which is
   deliberate: it's what makes the check ignore `// import MapKit` and
   `let s = "import MapKit"` without needing a real tokenizer, while still
   catching `@testable import`, `@_exported import`, and submodule-scoped
   imports (`import struct MapKit.MKCoordinateRegion`). **Known, accepted
   gap:** two imports joined by `;` on one line (`import Foundation;
   import MapKit`) are not detected — an earlier version tried to handle
   this by also treating mid-line `;` as a statement start, but that
   caused false positives for `;` inside strings/comments and was
   reverted. This style isn't produced by `swift-format` or Swift
   convention, so it's accepted as unlikely rather than chased further.
2. **`Package.swift` target-dependency graph** — parses `swift package
   dump-package --package-path Packages/EVPlannerKit` (JSON) via `jq` and
   validates each target's declared dependencies against the same
   allow-list as check 1 (`allowed_target_deps_for()` in the script,
   hand-mirrors `02-DEPENDENCY-RULES.md`). This exists because SPM
   structurally prevents an illegal *import*, but nothing stops an
   engineer from declaring an illegal *target dependency* directly in
   `Package.swift` — ADR-0001 names this exact residual risk and expected
   "the CI check in ADR-0001's sibling enforcement (import-lint)" to cover
   it, which it now does. The target-type filter is
   `select(.type != "test")` — a **deny-list**, not an allow-list of
   `"regular"`. This distinction matters and was itself a Codex-caught
   bug: an allow-list of `"regular"` would silently exempt SwiftPM's other
   non-test target types (`executable`, `macro`, `plugin`, `binary`,
   `system-library`) from validation too, not just tests. Verified
   concretely both ways: a real `.testTarget` passes cleanly, and a
   deliberately-added `.executableTarget` is correctly caught as
   `UNDOCUMENTED MODULE`.
3. **Feature modules restricted to MapKit's SwiftUI `Map` view** —
   `EVFeaturePlanning`/`Trip`/`Library`/`Settings` may `import MapKit` (for
   the `Map` view) but must not use `MKDirections`, `MKLocalSearch`, or
   `MKGeocoder` — those are `EVMapKitAdapters`' job per
   `docs/Architecture/01-MODULES.md`. Same-line `//` comments are stripped
   with `sed` before matching, as a heuristic (not a tokenizer) to reduce
   false positives; multi-line `/* */` comments are a known, unhandled
   gap, same posture as check 1. `EVMapKitAdapters` itself is exempt (it's
   not in the checked directory list).

All three checks fail loudly (non-zero exit, printed reason) rather than
silently passing — including an explicit guard that `Packages/EVPlannerKit/
Sources` actually exists and contains at least one module directory before
any check runs (an earlier version let bash's unmatched-glob behavior turn a
missing directory into a silent, unearned "OK").

## The Codex stop-gate review history (why this took several rounds)

This repo has a Codex stop-time review gate (`.claude` plugin hook) that
blocks ending a session if it finds unresolved issues in the diff. It caught
real bugs, not style nits, across several rounds while building
`check-imports.sh` and `verify.sh`. In order:

1. Initial `check-imports.sh` only matched imports at the literal start of a
   grep line with no attribute handling — missed `@testable import`,
   `@_exported import`, submodule-scoped imports, and multi-import lines.
2. Fix for #1 removed the line anchor entirely (matched "import ...
   framework" anywhere) — this created false positives on `// import
   MapKit` and `let s = "import MapKit"`.
3. Fix for #2 anchored on `^` **or** after a `;` (to still catch same-line
   multi-import) — this reintroduced false positives, because a `;` inside
   a string or comment isn't a real statement separator and grep can't
   distinguish them. Final fix: drop the `;` branch, anchor on `^` only,
   document the same-line-multi-import gap as accepted.
4. A full `codex:rescue` review (used a fresh thread, not resumed — user's
   choice via `AskUserQuestion`) found 2 High + 3 Medium issues in the
   broader Slice 0 diff: `swift test` not using `-warnings-as-errors`;
   only `SWIFT_TREAT_WARNINGS_AS_ERRORS` set, not the Clang/Obj-C
   equivalent; the dependency-graph gap described above; the MapKit-scope
   gap described above; `verify.sh` never exercising macOS. All fixed as
   described in the sections above.
5. While implementing the macOS destination matrix in `verify.sh`, hit a
   **bash 3.2 gotcha** (see below) — `"${empty_array[@]}"` throws "unbound
   variable" under `set -u` in bash 3.2 specifically for genuinely empty
   arrays (not just unset ones). Fixed with the
   `"${arr[@]+"${arr[@]}"}"` idiom, applied everywhere an array can be
   empty (`extra_args`, `SKIP_UI_TESTS_FOR` iteration). Verified the
   failure reproduced before the fix and was resolved after, with a
   minimal standalone repro, not just by re-running the full script.
6. Codex found the dependency-graph check (#2 above) would reject **every**
   future SwiftPM test target, since `dump-package` tags them
   `type: "test"` and nothing in the allow-list expected that. First fix
   used `select(.type == "regular")`.
7. Codex found that fix was "broader than the intended test-target
   exemption" — an allow-list of `"regular"` also silently exempts
   `executable`/`macro`/`plugin`/`binary`/`system-library` targets, not
   just tests. Changed to the deny-list `select(.type != "test")`,
   verified with both a real test target (still exempt) and a deliberately
   added `.executableTarget` (now correctly caught).

**Pattern worth repeating for future Codex-flagged fixes on this project:**
don't trust a fix that only makes sense in the abstract — reproduce the
*exact* literal scenario Codex describes (inject the real code pattern into
a scratch file, run the script, observe the failure) both before and after
the fix, restore the file, and re-verify clean. Nearly every round above had
an initial "fix" that still had a real, different bug, caught only by literal
reproduction.

## Verification status

Last full `./scripts/verify.sh` run (both destinations, after Slice 3 and
its Codex-review fixes): **exit 0** — confirmed via the log's actual exit
code (`./scripts/verify.sh > log 2>&1; echo $?`), not by eyeballing a
terminal tail, since a naive `| tail -N` on a two-destination `xcodebuild`
run can truncate before the second destination's final result line and
silently drop the real pipeline exit status.

- `check-imports.sh`: OK, all three checks pass.
- `swift test -Xswiftc -warnings-as-errors`: **121 tests, 18 suites, all
  passed** — Slice 1's 43 + Slice 2's 46 (89 total, as before) plus Slice 3's
  32 new: 2 `EVDomainTests/TripCheckpointTests` and 30 across the new
  `EVPersistenceTests` target (5 roundtrip suites, revision append-only +
  schema-version tests, restore-after-restart, CloudKit schema lint, and
  three Codex-review regression tests). Verified clean across 5 consecutive
  full runs, not just one, after the `.serialized` fix below (the flaky
  crash it fixes was intermittent, so a single clean run isn't sufficient
  evidence).
- `xcodebuild clean test`, `platform=iOS Simulator,name=iPhone 17 Pro`:
  succeeded, all 13 `EVPlannerUITests` test cases passed, `EVPlannerTests`
  passed.
- `xcodebuild clean test`, `platform=macOS`: succeeded, `EVPlannerTests`
  passed, `EVPlannerUITests` **target compiled** but its test execution was
  skipped via `-skip-testing:EVPlannerUITests`.
- Zero real compiler warnings in either run (grepped the full log for
  `: warning:` and `: error:` rather than trusting a truncated tail; only
  match was the pre-existing benign `appintentsmetadataprocessor` "no
  AppIntents.framework dependency" notice, which is not a warning
  `SWIFT_TREAT_WARNINGS_AS_ERRORS`/`GCC_TREAT_WARNINGS_AS_ERRORS` would or
  should catch).

**Known, accepted limitation:** macOS `XCUITest` automation requires an
interactive Accessibility/WindowServer session this sandboxed environment
doesn't grant — `EVPlannerUITests` fails to bootstrap at *runtime* on macOS
here for reasons unrelated to code correctness (confirmed directly: the app
and `EVPlannerTests` run fine on macOS, only UI-automation bootstrap fails).
This is why macOS UI-test *execution* is skipped by default in `verify.sh`
while still being *built* there (catches macOS-specific compile/build-setting
regressions without being gated by an environment limitation). This may not
apply on other machines/CI with a real login session — worth re-testing
without the skip flag if `verify.sh` ever moves to a different environment.

## bash 3.2 gotchas (this machine's `/bin/bash`, used by these scripts)

- No associative arrays (`declare -A` fails) — `check-imports.sh`'s
  `allowed_frameworks_for()`/`allowed_target_deps_for()` use `case`
  statements instead.
- Under `set -u`, `"${empty_array[@]}"` for a **genuinely empty** array
  (declared, zero elements) throws "unbound variable" — this is different
  from bash 4+ behavior and different from an unset variable. Workaround:
  `"${arr[@]+"${arr[@]}"}"`. Confirmed via minimal repro in this session;
  applies anywhere `verify.sh` builds an `xcodebuild` argument array that
  might end up empty.

## Environment facts (as observed this session, may drift over time)

- Xcode 26.6, Swift 6.3.3 toolchain, SDKs iOS 26.5 / macOS 26.5.
- `jq` 1.7.1, Codex CLI `codex-cli 0.146.0` at `/opt/homebrew/bin/codex`,
  both available.
- PHP 8.5.9, Composer 2.10.2, Docker 29.6.2 available locally for
  `EVPlannerAPI` work; no local `mariadb`/`mysql` client (dev DB would run
  via Docker).
- Signing team (local, see `Config/Signing.template.xcconfig`), `PRODUCT_BUNDLE_IDENTIFIER =
  de.linolaske.EVPlanner` — pre-existing, untouched this session.
- Git user `linolaske`; branch observed for this update:
  `slice5/codex-implementation`.

## Explicit next steps

1. **Slices 9 and 10 are implemented, reviewed, and committed.**
2. **Slice 11 — traffic** is the next product slice per
   `08-IMPLEMENTATION-SLICES.md` (`TrafficReevaluationPolicy`, materiality
   decision, replan wiring; depends on Slice 10). **Not started; awaiting
   explicit instruction to begin** — per this session's own mandate, no
   Slice 11 work happens without it.
3. **`EVPlannerAPI`'s fate needs a decision** — its entire premise (a proxy
   for GoingElectric) is now obsolete per ADR-0019. Delete, archive, or
   repurpose — not decided here, not this repo's call to make unilaterally.
4. Slice 11 builds on Slice 10's `ActiveTripSession`/`ReplanFromCheckpointUseCase`
   and Slice 8's `PlanTripUseCase`.
5. Open decisions from the plan remain unresolved and are listed with which
   slice they block in `docs/Architecture/08-IMPLEMENTATION-SLICES.md`'s
   final table (elevation data source — Slice 1's part done, model ready
   with the grade term neutral, full resolution still open; per-segment speed/road
   class, ambient temperature, the revocation signature, and Tier C smoke tests;
   price
   data source, vehicle database sourcing — the estimator is done but real
   vehicle data sourcing is separate, background location scope,
   localization expansion beyond Slice 5's DE/EN scope,
   checkpoint/location-history retention,
   diagnostics opt-in mechanism). `isFavorite` (ADR-0018), GoingElectric terms of
   use / `EVPlannerAPI` hosting-TLS (ADR-0019 — resolved/void respectively), and
   Info.plist secret injection (ADR-0024) are no longer open decisions.
6. `NavigationProgress` was built in Slice 10 — in-memory-only, carried
   through `ActiveTripSession`'s `Snapshot`, never persisted as its own
   field (`TripCheckpoint`, added in Slice 3, remains scoped to the
   `ActiveTrip` state-machine snapshot only). `SyncMetadata` (also listed
   under `03-DOMAIN-MODEL.md`'s "Trip Aggregates" section) is still **not**
   built. `SyncMetadata`'s tombstone fields
   (`04-PERSISTENCE-AND-SYNC.md`'s "Conflict rules" section) weren't added
   to any Slice 3 record either — no slice yet actually needs multi-device
   deletion-conflict handling (that's Slice 15's `FileExportSyncService`/
   `SimulatedMultiDeviceSyncService` concern); adding tombstone fields now
   would be exactly the speculative-ahead-of-need pattern this project's
   slices have consistently avoided.
7. `PersistenceContainerFactory`'s `cloudKitDatabase: .none` for
   `SyncedStore` (both configurations, actually — see "Slice 3" above) is a
   deliberate stand-in until the paid Apple Developer Program membership
   `PLATFORM_STRATEGY.md` requires exists; flipping it to `.automatic` for
   `SyncedStore` at that point is additive, not a redesign, since the schema
   was already written to CloudKit's constraints (ADR-0005).

## iOS UI refactor against the newest target mockups (2026-08-10)

This iOS-focused pass implemented the information hierarchy of the newer iPhone
reference mockups (removed from the repository before publication) while preserving the map-first shell and
honest-data rules established by the preceding correction pass.

### What changed

1. **Compact browse hierarchy.** On compact-width iPhone, the profile action
   moved from a floating map control into `BrowseSheetView`'s header beside the
   search field. Regular-width iPad and macOS retain the dedicated profile row
   above sidebar browse content. `EVSheetDetent.compact` increased from 140 to
   220 points so the search/profile header and quick-access row are visible at
   rest.
2. **Quick access.** The vertical Home/Work/Favorites place rows became a
   horizontally scrolling `EVQuickAccessChip` row with Home, Work, Favorites,
   and More. No saved-place or recent-destination persistence was introduced;
   all four chips remain honest noninteractive placeholders.
3. **Explicit shell stages.** `MapShellModel.Stage` now distinguishes a search
   request in flight (`searching`) from resolved results (`searchResults`) and
   represents active or failed trip presentation as `navigating`.
   `AppRootView` translates `ActiveTripModel.state` into that presentation stage,
   and inspector visibility now reads only the shell stage instead of combining
   two presentation sources.
4. **Zoom-dependent station annotations.** The pure
   `StationAnnotationBuilder` chooses deterministic grid clusters at a viewport
   diagonal of at least 20 km, icon-only pins from 3 km to below 20 km, and
   provider/price pills below 3 km. Individual rendering is capped at 150 full
   annotations, labels at 40; excess stations remain selectable as quiet dots.
   Cluster selection zooms the map in. ADR-0030 records the policy and why the
   SwiftUI map uses a custom grid instead of UIKit-only clustering.
5. **Honest station prices.** `ResolveStationPricesUseCase` reuses
   `EffectivePriceResolver`; it adds no pricing rule. Since no
   `PriceObservation` producer exists, only a user's `PersonalTariff` can produce
   a value. Viewport results resolve with an unknown country, while station
   detail reverse-geocodes the one selected station so country-scoped tariffs
   can apply. `StationDetailSheetView` now displays that resolved amount or range
   instead of always reporting unavailable (ADR-0031).
6. **Saved-route facts.** `SavedRoutesModel` fetches each plan's existing head
   `TripPlanRevision`; `SavedRouteRow` shows its real stop count and travel time
   when both are available and otherwise preserves the prior date/status
   fallback. No persistence or schema changed, and no route name or destination
   is shown because `TripPlan` has neither field.
7. **Reusable visual components.** `EVMapMarkerPill`, `EVMapClusterBadge`, and
   `EVQuickAccessChip` were added to `EVDesignSystem`. They depend only on
   SwiftUI/`EVCore`, provide dedicated light- and dark-mode state previews,
   preserve a 44-by-44-point minimum target, and never encode station category
   by color alone.
8. **Composition-root extraction.** `MapSurface.swift` mechanically extracts
   the map layer and map-mode/traffic overlay from `AppRootView`; model ownership
   and behavior remain in the composition root.

### Deliberate deferrals

- The macOS target mockup's bottom tab-bar-style sidebar was not implemented;
  this pass was explicitly iOS-focused. macOS was required to keep building and
  testing clean, not to adopt that reference layout.
- Weather/AQI overlays remain optional later work because there is no data
  source. Provider logos and branding were intentionally not copied from the
  visual references.
- Home, Work, Favorites, recents, and More still have no persistence or invented
  behavior. This is unchanged scope, not a partially implemented interaction.
- Start, search, and Profile screenshots were recaptured on-device against the
  current build (`docs/ui/screenshots/01-ios-start.png`, `02-ios-search.png`,
  `04-ios-profile.png`). Route preview, a selected/priced station marker, and a
  many-stations/cluster viewport were **not** captured this pass — this
  session's simulator had no live network egress, so MapKit place search never
  returned a result to select. `docs/ui/PREVIEW_MATRIX.md` records this
  explicitly as an open gap, not a silently stale screenshot.

### Verification

The completed implementation was verified before this documentation-only phase;
the documentation pass did not rerun the suites:

- **462 tests passed.**
- `xcodebuild` was green for both the iOS Simulator and macOS destinations.
- `scripts/check-imports.sh` completed cleanly.
- `scripts/verify.sh` passed three consecutive full runs.

### Independent review and its resolution

A fresh, read-only Codex instance reviewed the full working-tree diff against
`UI_VISION.md`, the target mockups, and this codebase's own architecture
rules. Verdict: the compact-iPhone hierarchy genuinely matches the newest
mockup, not just technically compiles. It could not independently execute
`swift test`/`check-imports.sh`/the macOS `xcodebuild` build in its own
sandbox (temp/lock-file write restrictions), so the claimed verification
numbers above are this session's own runs, not independently re-confirmed —
noted honestly rather than glossed over. No Critical or High findings.

Medium findings, all fixed:

- **`StationAnnotationBuilder.swift`'s individual-cap ordering used a plain
  UUID sort**, ignoring category/power entirely — contradicting its own doc
  comment, which claimed a planned-stop/preferred-provider station would
  "survive the `.dot` cutoff last among peers." A real bug: such a station
  could be silently demoted to a plain dot purely because its UUID sorted
  late. Fixed by reusing the same category→power→ID total ordering the
  cluster-representative path already used. New test:
  `plannedStopSurvivesTheIndividualCapAheadOfStandardStations` (fails under
  the old ordering, passes under the fix).
- **Cluster coordinate averaging summed members in original input order.**
  Floating-point addition is commutative but not associative, so a 3+-member
  cluster's averaged coordinate could differ in its last bit(s) purely by
  input order — the existing `clusteringIsIndependentOfInputOrder` test never
  caught this because its multi-member cluster only had two members (order
  reversal of two addends is bit-exact; the non-associativity only shows up
  regrouping three or more). Fixed by sorting members by a content-derived key
  before summing. New test:
  `clusterCoordinateIsIndependentOfInputOrderWithThreeOrMoreMembers`.
- **`ChargingStationMarker`'s `.dot` rendering suppressed the SF Symbol
  entirely**, leaving `.standard` and `.preferredProvider` — which share the
  same circular shape — distinguishable only by color at dot size, violating
  this codebase's own "category is never color-only" rule. Fixed by always
  showing the symbol (smaller font at dot size) instead of an empty string.
- **A resolved personal-tariff price could sit next to a "Personal tariff:
  unavailable" row** in `StationDetailSheetView`, because `AppRootView` always
  passes `personalTariff: nil` (deliberately, to avoid duplicating
  `EffectivePriceResolver`'s matching logic in a view) while still passing a
  real resolved `price`. Fixed by falling back to an honest "a personal tariff
  applied" indicator when `price?.source == .personalTariff` but no
  `PersonalTariff` object was supplied.
- **`PlanningMapLayer.category(for:)` implemented real categorization
  precedence (planned stop → access restriction → data confidence → preferred
  provider) inside a SwiftUI view.** Moved to `StationCategory.resolve(for:
  plannedStopIDs:preferredOrganizationIDs:)`, a pure static function alongside
  the rest of `StationCategory`'s vocabulary in `StationAnnotationBuilder.swift`;
  the view now only calls it.

Low findings, fixed:

- The price-resolution child `Task` inside `ChargingStationsModel.search(...)`
  was generation-guarded (so a superseded search's price could never
  overwrite a newer one) but not itself cancelled when superseded — wasted,
  not incorrect, work. Now tracked in `priceTask` and cancelled alongside
  `searchTask` at the start of every new `search()` call.
- Price-to-string formatting (amount → range → unavailable) was duplicated
  between `PlanningMapLayer` and `StationDetailSheetView`. Extracted to
  `EffectivePricePresentation.string(for:unavailable:)` in
  `EVFeaturePlanning/Models/EffectivePricePresentation.swift`; both callers
  now share it, each still supplying their own context-appropriate
  "unavailable" string.

Low findings left as documented, open items rather than fixed: exact
3km/20km/40/150 threshold-boundary unit tests, and on-device verification of
`EVMapMarkerPill`/`EVQuickAccessChip` at `.accessibility5` — both already
tracked in `docs/ui/PREVIEW_MATRIX.md`'s existing "remaining work" list, not
new gaps introduced by this pass.

Also fixed while addressing the above: the three new `EVDesignSystem`
components (`EVMapMarkerPill`, `EVMapClusterBadge`, `EVQuickAccessChip`) only
had dark-mode `#Preview`s despite their preview titles claiming "Light and
Dark" — a real, if minor, documentation/implementation mismatch the
independent-review dispatch prompt itself surfaced while grounding its
context. Added the missing light-mode previews and corrected
`PREVIEW_MATRIX.md`'s Light column for those five rows accordingly.

Re-verified after all fixes: **464 tests passed** (462 + 2 new), `swift build`
clean, `scripts/check-imports.sh` clean.

### Stop-gate finding: saved-route enrichment was all-or-nothing

An automated stop-time review caught what the independent review pass above
did not: `SavedRoutesModel.load()` fetched each plan's head revision inside
the *same* `do` block as `fetchAllPlans()`. A single plan's `fetchRevision`
throwing - a corrupt/legacy revision, a transient persistence error - took
the entire already-successfully-fetched list down to `.failed(...)`, even
though `fetchAllPlans()` had already succeeded and every other plan's
revision may have loaded fine. This directly contradicted the pass's own
stated design intent ("Fehlt eine Revision, bleibt die Zeile bei Datum +
Status statt zu raten") - a *missing* revision (`fetchRevision` returning
`nil`) degraded gracefully, but a *throwing* one did not.

Fixed by giving each plan's revision fetch its own `do`/`catch`: a
non-cancellation error degrades that one row to the date/status fallback
(`revision = nil`) instead of failing the whole list; `CancellationError`
still propagates to `load()`'s own handling so cancelling a load still
correctly resets to `.idle` rather than silently reporting a degraded
`.loaded` state. New test:
`oneRevisionFetchFailureDegradesOnlyThatRowNotTheWholeList` (a repository
that throws for one specific revision ID while the rest succeed; asserts
`state == .loaded`, both plans present, and only the broken one has
`stopCount`/`travelTime == nil`).

Re-verified: **465 tests passed** (464 + 1 new), both `xcodebuild`
destinations green, `scripts/check-imports.sh` clean, one full `verify.sh`
run green.

## Own vehicle (2026-12-27)

- A person adds, edits and chooses their car in Profile → vehicles; planning uses it. The sample car is no longer seeded. Deleting a car and personal tariffs are later stages.
- Live planning works with real station data (lenient decoding, provider country, candidate thinning, fixed start region). See `docs/entscheidungen.md`.
- Open: arrival charge and charging cost show as unavailable; the start map is crowded with station markers; no App Store Connect record exists yet, so there is no TestFlight build.

## Ended trips (2026-12-27)

- Ending or arriving completes the plan; `ResumeActiveTripUseCase` completes stale active plans from earlier builds; a second start is refused while a trip runs.
- Saved routes show translated status names instead of the localization key.
- Open: the same key interpolation exists in `ProfileSheetView.localizedProfileName` and `ChargingStationMarker`; the saved routes list inside the browse sheet shows only one row.

## One route run per destination (2026-12-28)

- A destination choice fetches directions once; map lines and plan come from that run. The preview use case and its copied energy calculation are gone.
- A chosen alternative is planned from the fetched routes and selected only when its plan is ready; an infeasible one stays unselected.
- Open: the map camera does not fit the route; after a relaunch the navigation map has no route line.
