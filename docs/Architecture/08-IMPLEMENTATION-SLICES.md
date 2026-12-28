# Implementation Slices

Status: Accepted · Source requirement: `docs/engineering/ROADMAP_SEED.md` (which this
document refines, per the roadmap's own instruction: "Architect must refine").

## Definition of Done, per slice

Every slice below is done only when all of `CLAUDE.md`'s Definition of Done items
hold, most concretely:
1. Acceptance criteria for that slice are demonstrably satisfied.
2. Unit tests cover domain behavior and edge cases (`07-TESTING-STRATEGY.md`).
3. Integration tests cover adapter contracts where the slice touches an adapter.
4. UI has accessibility identifiers and VoiceOver labels, where the slice has UI.
5. iPhone/iPad/Mac behavior considered; deviations intentional and stated.
6. Persistence migration impact addressed, where the slice touches persistence.
7. Privacy/security implications documented, where relevant.
8. `xcodebuild` succeeds for the relevant scheme and destination(s).
9. Codex review has no unresolved critical/high findings.

## Slice table

| # | Slice | Core deliverable | Test focus | Depends on |
|---|---|---|---|---|
| 0 | Foundation | `Package.swift` with all module targets (empty bodies), build settings fixed (`02-DEPENDENCY-RULES.md` enforcement), `check-imports.sh`, `verify.sh` repaired to `SCHEME=EVPlanner`, shared scheme committed, template `Item`/`ContentView` removed | Build succeeds for iOS Simulator + macOS; import-lint fails on a deliberately introduced violation | — |
| 1 | **Vehicle & Energy** | `EVCore` units, `VehicleProfile`, `ConsumptionModel`/`EnergyModel`, `ChargingCurve`, `ConnectorCapability`, `SegmentEnergyEstimator`, `ReachabilityEnvelopeCalculator`, `ChargingDurationEstimator` | Golden fixtures (2 reference vehicles), property-based tests (see `07-TESTING-STRATEGY.md`) | Slice 0 |
| 2 | Plan state machine | `TripPlan`/`TripPlanRevision` types and transitions, `ActiveTrip` state machine | Transition tests, forbidden-transition tests | Slice 1 |
| 3 | Persistence — **Done** | SwiftData Synced/Local store, record types, mappers, repositories | Roundtrip, restore-after-restart, CloudKit-rule lint | Slice 2 |
| 4 | Route adapter + GoingElectric direct client/cache/config — **Implemented with listed deferrals** | Geo/route/charging domain types; MapKit `DirectionsPort` adapter with waypoint-leg stitching and adapter-side uniform-speed segmentation; `PreviewRouteEnergyUseCase`; GoingElectric radius client, normalization, typed failures, 24h `LocalStore` cache; `Config/Secrets.xcconfig` convention and composition seams. Absorbs the originally planned Slice 6 client/cache/config scope; runtime Info.plist injection, pagination, corridor tiling, and Tier C smoke tests remain open. | Tier A domain/application tests and Tier B MapKit/client/cache/persistence contracts; no live-provider Tier C | Slices 1, 3 |
| 5 | iPhone planning canvas — **Implemented with listed deferrals** | `EVDesignSystem` v1; submit-triggered MapKit place search behind `PlaceSearchPort` for both origin and destination; reference-vehicle seeding; `PlanningCanvasModel`; route-alternative map and one itinerary row per complete `RouteCandidate`. No `LocationPort`/current-location origin; no charging-stop selection (Slice 8); macOS composition remains deliberately minimal until Slice 14; DE/EN localization uses per-module `.lproj/Localizable.strings`, not `.xcstrings`. | Formatter/accessibility-id tests; place-search adapter and use-case contracts; planning-model state/error tests; light/dark and accessibility-Dynamic-Type `#Preview` matrix only, with no automated snapshots | Slice 4 |
| 6 | Charging-data disclosure UI — **Implemented with listed deferrals** | Checked-in Info.plist closes runtime secret injection (ADR-0024); shared 24h age policy; cache-first nearby-station use case; caller-driven station model; localized list/row/detail surfaces with confidence, source attribution/detail links, and strictly-over-one-hour fetch-time disclosure. No device-location derivation or force refresh; corridor tiling/pagination/merge-dedup remain Slice 7; optimizer results remain Slice 8. | Domain/application boundary and cache behavior; model state/error behavior; attribution, link, age disclosure, accessibility, and localized UI coverage | Slice 5 |
| 7 | Charging intelligence — **Implemented with listed deferrals** | Ordered overlapping corridor tiling; sequential bbox queries with pagination capped at 10 pages/tile; same-source/proximity identity reconciliation; connector, access, opening-hours, power, and global-exclusion filtering. Real per-station country-scoped exclusion enforcement remains Slice 9; real routed detour distance remains Slice 8+; GoingElectric's undocumented `startkey` continuation is interpreted as the running raw-result offset. | Tiling/pagination contracts, dedup fixtures, phantom-charger classification, constraint pass/fail cases | Slices 4, 6 |
| 8 | Optimizer — **Implemented with listed deferrals** | `StopOptimizer` label-correcting forward-DAG search over `(candidate, arrivalSoC bucket)` states with two-pass phantom-charger enforcement; `RouteEnergyProjector` and `Polyline.nearestPoint` for along-route SoC/position projection; `PlanExplanation`/`PlanExplanationBuilder`; `PlanTripUseCase` orchestrating stages 1/3/4/5–7/8/11/12 for the primary route across all four shipped profiles; route comparison UI (`RouteComparisonModel`/`RouteComparisonView`). `monetaryCost`/`providerPreference`/`amenityFit` are excluded from the cost sum until Slice 9/12 supply real data; every stop charges to a fixed 80% target (dynamic per-stop charge targets are future work); only the primary route candidate is optimized, not every alternative; candidate along-route positions and the driving-cost denominator still use `Polyline` great-circle geometry while destination/energy projection uses summed adapter segment distances (documented residual risk, not expected to change stop selection for real MapKit routes but not proven equal). | Profile comparison (`fastest`/`cheapest`/`balanced`/`fewestStops`), explanation completeness, multi-stop chaining, phantom-charger enforcement | Slice 7 |
| 9 | Pricing & country policy — **Implemented with listed deferrals** | `Money`/`CurrencyCode`; pricing/provider-policy domain types; `EffectivePriceResolver`, `CountryPolicyResolver`, `TripCostCalculator`; a `ReverseGeocodingPort`/MapKit adapter; country-scoped exclusion activation in `ConstraintFilter` (both the `CountryChargingPolicy`-owned list and `PlannerConstraint`'s own pre-existing list); `monetaryCost`/`providerPreference` wired into `StopOptimizer`; `PersonalTariff`/`CountryChargingPolicy` persistence; `TripPlanRevisionPayloadV2` so a frozen plan (route/stops/cost/explanation/profile) actually round-trips through `TripPlanRevision`. No live provider price source exists yet; no `EVFeatureSettings` UI for entering tariffs/policies. | Border-crossing, tariff validity, currency, cross-currency scoring | Slice 7 |
| 10 | Active trip — **Implemented with listed deferrals** | `ActiveTripSession` actor (multi-subscriber `Snapshot{trip, progress}` stream, optimistic-concurrency `update(expecting:trip:progress:)`); `ActiveTripTransitionRecording` port + `PersistenceStore` implementation (trip-then-checkpoint ordered saves, each rolled back on its own failure, retry-safe via checkpoint identity rather than trip-value equality, coherence-checked, globally unique checkpoint ids); `StartNavigationUseCase`/`RecordCheckpointUseCase`/`ResumeActiveTripUseCase`/`ReplanFromCheckpointUseCase`; `ActiveTrip.rebound(toRevision:totalLegCount:)`; `EVFeatureTrip`'s first real screen (`ActiveTripView`/`ActiveTripModel`), composed alongside `EVFeaturePlanning` in a `TabView`. No production flow yet creates a `TripPlan`/persists an initial `TripPlanRevision`, so `StartNavigationUseCase` has no reachable UI trigger and `ResumeActiveTripUseCase` harmlessly no-ops on every launch; `ActiveTripSession` is one-per-scene, not yet a genuine app-wide singleton (Slice 14's concern); replan reconstructs only the destination (from the frozen route's endpoint) and drops intermediate waypoints. | Restart simulation via two independently-constructed containers at the same on-disk files; session multi-subscriber and optimistic-concurrency tests; use-case typed-error coverage; 10 dedicated `recordTransition` persistence tests (real `ModelContainer`, not fakes) covering ordering, rollback, retry-after-partial-failure, conflicting-caller rejection, non-monotonic-timestamp robustness, checkpoint/trip coherence, and global id uniqueness | Slices 3, 8 |
| 11 | Traffic | `TrafficReevaluationPolicy`, materiality decision, replan wiring | Threshold boundary scenarios, no-flapping test | Slice 10 |
| 12 | POI & amenities | `AmenityRanker`, add-stop-during-navigation use case | Radius, opening-hours, context preservation | Slices 8, 10 |
| 13 | iPad workspace | Split-view planning composition, station comparison panes | Layout, multitasking | Slice 5 |
| 14 | macOS workstation | Sidebar/inspector/menu/keyboard/drag-and-drop/multiwindow composition | Menu, keyboard, pointer interaction tests | Slice 5 |
| 15 | Library & sync abstraction | `FileExportSyncService`, `SimulatedMultiDeviceSyncService`, route library UI | Conflict matrix, active-trip protection | Slices 3, 10 |
| 16 | CloudKit | `CloudKitSyncService` *(after Developer Program membership)* | Multi-device, schema deployment | Slice 15; paid membership |
| — | Later, own plan each | CarPlay (ADR-0015), Foundation Models (ADR-0016), MCP | — | Core app functional |

**Slice 3 scope note:** `TripCheckpoint` (named in `01-MODULES.md`'s aggregate
list but not yet field-shaped anywhere) was defined in this slice, scoped to
the `ActiveTrip` state-machine snapshot only — no coordinate/live-progress
data, since `NavigationProgress` needs `Coordinate`/geo primitives that don't
exist until Slice 4. Repository ports (`VehicleProfileRepository`,
`TripPlanRepository`, `ActiveTripRepository`, `TripCheckpointRepository`,
all in `EVApplication`) are **CRUD only** — live observation
(`AsyncSequence`) is deferred to Slice 10's `ActiveTripSession`, the first
actual consumer of it, rather than speculatively added here. See
`docs/PROGRESS.md`'s "Slice 3" section for the full implementation detail and
the payload-vs-flat-attribute design table.

## Acceptance scenario coverage

Every scenario in `docs/product/ACCEPTANCE_SCENARIOS.md` is covered by exactly the
slice(s) below — if a future slice is added or reordered, this table must be updated
in the same change, per this document's own completeness requirement.

| Acceptance scenario | Slice(s) |
|---|---|
| Cross-device planning | 3, 15 |
| Offline local-first behavior | 3 |
| Active-trip conflict protection | 3, 10, 15 |
| Resume after charging | 10 |
| Traffic replan | 11 |
| Country provider rules | 9 |
| Personal tariff | 9 |
| Amenity-aware charger search | 12 |
| Add stop during navigation | 12 |
| Phantom charger protection | 7, 8 |
| App termination | 10 |
| Platform-appropriate presentation | 5, 13, 14 |
| AI safety | later (Phase 7, out of scope for this plan) |

## Engineering-constraint enforcement map

Every bullet under `CLAUDE.md` §"Engineering constraints" has a named enforcement
point — this table is the verification artifact for plan §10 item 3.

| Constraint | Enforced by |
|---|---|
| Native Swift/SwiftUI, no cross-platform UI framework | Module catalog (`01-MODULES.md`) — only SwiftUI is a UI dependency anywhere |
| Shared domain/application logic, platform-specific presentation | `00-OVERVIEW.md` module graph; Slices 5, 13, 14 |
| CarPlay optional, not required for core builds | ADR-0015; `02-DEPENDENCY-RULES.md` composition-root rule |
| Swift Concurrency, strict concurrency checking | Slice 0 (`SWIFT_VERSION = 6.0`), `Sendable` requirement in `03-DOMAIN-MODEL.md` |
| Value types and explicit state machines for trip/navigation state | `03-DOMAIN-MODEL.md` |
| Domain layer import restrictions | `02-DEPENDENCY-RULES.md` (structural + `check-imports.sh`) |
| External providers behind protocols/adapters | `01-MODULES.md` ports list; ADR-0008 |
| Persist active trip, revisions, vehicle, checkpoints, provenance, country policies, tariffs | `04-PERSISTENCE-AND-SYNC.md` storage table |
| Cloud sync behind `TripSyncService`; local + export/import before CloudKit | `04-PERSISTENCE-AND-SYNC.md` staging section; ADR-0005 |
| No secrets in app bundle or repository | ADR-0019 records a narrow, documented exception for the GoingElectric key specifically (GoingElectric's own terms require direct on-device access); `CLAUDE.md` states this is scoped to GoingElectric only. Still enforced for every other credential. |
| Server-side credentials/aggregation behind a backend boundary | Void for GoingElectric specifically (ADR-0019 supersedes ADR-0009 — no backend exists for it); still the default for any future provider integration that doesn't have an equivalent documented ADR. |
| `xcodebuild` builds/tests; warnings as errors in CI | Slice 0; `scripts/verify.sh` |

## Recommended first slice

Summary: **Slice 0** is a mechanical prerequisite (nothing else can be verified
without it). **Slice 1** is the recommended first *content* slice — zero
dependencies on any of the ten open decisions listed below, fully deterministic and
testable without a simulator, and the foundation every later numeric calculation
(reachability, duration, cost, optimizer) builds on.

## Open decisions blocking later (not earlier) slices

Tracked in full in the plan document §11; repeated here against the slice they
block so they surface at the right time instead of all at once:

| Decision | Blocks |
|---|---|
| Elevation data source | Slices 1 (partial — model ready, grade term zero), 4 |
| Per-segment speed/road-class source (MapKit exposes no per-step time/speed/road class; Slice 4 uses route-average speed) | Slice 7 or first precision-driven consumer |
| Ambient-temperature data source (`RouteSegment` is ready; production value is currently `nil`) | First weather-aware energy slice |
| GoingElectric credential-revocation signature (no documented signature; 401/403 remain per-request rejection) | Any cache-wide automatic revocation wipe |
| Tier C live MapKit/GoingElectric smoke tests | Provider-release confidence follow-up |
| Price data source beyond `PersonalTariff` — Slice 9 built `EffectivePriceResolver`/`TripCostCalculator` and their full resolution logic against fixture data; GoingElectric supplies no live price field (`06-API-CONTRACT.md`), so `PriceObservation` remains unpopulated by any real adapter | A future provider-integration slice |
| Vehicle database sourcing (manual vs. curated vs. external) | Slice 1 (data only, not the estimator) |
| Background location scope and App Review justification | Slice 10 |
| Localization scope beyond DE/EN — Slice 5 scope addressed by ADR-0023: DE/EN with per-module `.lproj` catalogs; expansion beyond DE/EN remains open for a later slice | Later localization expansion |
| Checkpoint/location-history retention periods | Slice 3, 10 |
| Diagnostics opt-in mechanism and scope | Slice 15 (or later, privacy review) |

**Resolved:** `isFavorite` as flag vs. status (deviation from
`PRODUCT_SPEC.md`) — closed in Slice 2 as ADR-0018: `TripPlan.isFavorite` is
an orthogonal `Bool`, never a `Status` value, because a single-status enum
cannot represent "active and favorited" or "completed and favorited."

**Resolved:** Info.plist secret-injection mechanism — closed in Slice 6 as
ADR-0024: the app target uses a checked-in `EVPlanner/Info.plist`, disables
generated Info.plist synthesis, and excludes that file from synchronized-folder
resource membership.

**Resolved:** GoingElectric terms of use (rate limits, cache duration,
attribution, bulk access) — closed as ADR-0019: direct on-device access, a
strict 24-hour cache TTL, mandatory visible attribution + link per station,
no CloudKit sync of raw data. Blocks Slice 6 the same way the open question
did, but the shape is now decided, not open.

**Void, not resolved:** `EVPlannerAPI` hosting and TLS — there is no longer a
proxy to host (ADR-0019). The `EVPlannerAPI` sibling repo's entire premise no
longer applies to this project; whether to delete, archive, or repurpose it
is a decision for the project owner, out of scope for this repo's own slice
work (cross-repo changes stay out of scope per this project's existing
session discipline).
