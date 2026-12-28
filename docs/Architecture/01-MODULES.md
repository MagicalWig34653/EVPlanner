# Module Catalog

Status: Accepted · See `00-OVERVIEW.md` for the graph and `02-DEPENDENCY-RULES.md` for
enforced imports. All modules are library targets of the single local package
`Packages/EVPlannerKit`.

## EVCore

**Purpose:** shared primitives with no domain meaning of their own.

**Contains:**
- Unit value types: `Distance`, `Energy`, `Power`, `Speed`, `StateOfCharge`,
  `Currency` + `Money`, `Temperature`, `Duration` wrappers with explicit units
  (no bare `Double` crossing a module boundary — see ADR-0004 rationale).
- Geo primitives: `Coordinate` (lat/lon, not `CLLocationCoordinate2D`),
  `BoundingBox`, `Polyline`, great-circle distance helpers.
- Typed identifiers: `TripPlanID`, `TripPlanRevisionID`, `ActiveTripID`,
  `TripCheckpointID`, `VehicleProfileID`, `ChargingSiteID`, etc. — all thin
  `RawRepresentable<UUID>` wrappers so `TripPlanID` and `VehicleProfileID` cannot be
  swapped by mistake at a call site.
- Time is represented with Foundation values; the testable `ClockProviding`
  port and production `SystemClock` live in `EVApplication` and
  `EVAppComposition`, respectively.
- `ISOCountryCode` value type.

**Depends on:** Foundation only.

## EVDomain

**Purpose:** every domain concept from `ENGINEERING_BRIEF.md`, modeled as
`Sendable`/`Codable` value types, plus the pure services that operate on them.

**Contains (types):** `VehicleProfile`, `EnergyModel`, `ChargingCurve`,
`ConnectorCapability`, `RouteRequest`, `RouteCandidate`, `RouteSegment`,
`RouteCorridor`, `EnergyEstimate`, `ChargingStation`, `ChargingSiteIdentity`,
`ChargingDataObservation`, `ChargingStopCandidate`, `ChargingStopPlan`, `TripPlan`,
`ActiveTrip`, `TripCheckpoint`, `NavigationProgress`, `PlannerConstraint`,
`ProviderPreference`, `ExclusionRule`, `ExclusionScope`, `DataConfidence`, `PlanExplanation`,
`TripPlanRevision`, `SyncMetadata`, `CountryChargingPolicy`, `PriceObservation`,
`PersonalTariff`, `EffectivePrice`, `AmenityRequirement`, `AmenityObservation`,
`TrafficReplanDecision`. Full shapes are in `03-DOMAIN-MODEL.md`.

**Contains (services, all pure functions/structs — no I/O, no singletons):**
`SegmentEnergyEstimator`, `ReachabilityEnvelopeCalculator`,
`ChargingSiteIdentityResolver` (dedup), `ConstraintFilter`,
`ChargingDurationEstimator`, `ReliabilityScorer`, `CountryPolicyResolver`,
`EffectivePriceResolver`, `TripCostCalculator`, `AmenityRanker`, `StopOptimizer`
(the labeling search), `TrafficMaterialityPolicy`, `IncrementalReplanner`. See
`05-PLANNING-PIPELINE.md` for how these compose.

**Depends on:** Foundation, `EVCore`.

**Forbidden:** SwiftUI, UIKit, AppKit, MapKit, CoreLocation, SwiftData, CarPlay,
FoundationModels. See `02-DEPENDENCY-RULES.md` for why `CoreLocation` is banned here
specifically (it is easy to assume it's harmless).

## EVApplication

**Purpose:** orchestrates `EVDomain` services against the outside world through
**ports** — the only abstractions that may represent "something adapters
implement." This is the sole module allowed to define a `protocol` that a
concrete adapter conforms to.

**Ports (protocols):**
- `DirectionsPort` — route requests, alternatives, traffic-aware ETAs.
- `ChargingStationPort` — corridor/nearby station queries.
- `PlaceSearchPort` — amenity/POI search.
- `LocationPort` — a one-shot current-coordinate read for planning origin and
  explicit recenter actions (ADR-0027). It is not a heading, background-update,
  or live-navigation stream.
- `ReverseGeocodingPort` — resolves a coordinate's `ISOCountryCode` for
  per-station country policy resolution (ADR-0013, Slice 9).
- `TripPlanRepository`, `ActiveTripRepository`, `TripCheckpointRepository` — CRUD +
  observation for the four core aggregates.
- `PersonalTariffRepository`, `CountryChargingPolicyRepository` — CRUD for
  pricing/provider-policy configuration (Slice 9).
- `TripSyncService` — synchronize/export/import; see `04-PERSISTENCE-AND-SYNC.md`.

**Use cases (application services, one type per acceptance scenario in
`docs/product/ACCEPTANCE_SCENARIOS.md`):** `PlanTripUseCase`,
`PersistPlannedTripUseCase`,
`StartNavigationUseCase`, `RecordCheckpointUseCase`, `ResumeActiveTripUseCase`,
`ReplanFromCheckpointUseCase`, `ReevaluateTrafficUseCase`, `AddAmenityStopUseCase`,
`ExcludeStationUseCase`, `AdoptRemoteRevisionUseCase`, `ApplyPersonalTariffUseCase`,
`SetCountryProviderPolicyUseCase`, `ComparePlansUseCase`.

**`ActiveTripSession`** — a Swift `actor` owning the canonical, single source of
truth for the in-progress navigation state described in `ENGINEERING_BRIEF.md`
("The active trip owns canonical navigation state"). iPhone, iPad, and macOS scenes
observe it through `AsyncSequence`/`@Observable` projections; a future CarPlay scene
observes the same actor. UI dismissal never deallocates it — it is owned by
`EVAppComposition`, not by a view's lifecycle.

**Depends on:** Foundation, `EVCore`, `EVDomain`. Same forbidden list as `EVDomain`.

## EVPersistence

**Purpose:** the only module that imports `SwiftData`. Implements
`TripPlanRepository`, `ActiveTripRepository`, `TripCheckpointRepository`.

**Contains:** `@Model` record types (distinct from `EVDomain` value types — see
ADR-0004), bidirectional mappers, the two-store `ModelContainer` setup (`04-PERSISTENCE-AND-SYNC.md`),
`FileExportSyncService` and `SimulatedMultiDeviceSyncService` (both implement
`TripSyncService`).

**Depends on:** Foundation, SwiftData, `EVCore`, `EVDomain`, `EVApplication` (for the
port protocols it implements).

## EVMapKitAdapters

**Purpose:** the only module that imports `MapKit`/`CoreLocation`. Implements
`DirectionsPort`, `PlaceSearchPort`, `LocationPort`, `ReverseGeocodingPort`.

`CoreLocationAdapter` implements `LocationPort` as a one-shot read over
`CLLocationUpdate.liveUpdates()`; it returns the first valid coordinate rather
than exposing the underlying async sequence (ADR-0027).

**Depends on:** Foundation, MapKit, CoreLocation, `EVCore`, `EVDomain`,
`EVApplication`.

## EVChargingAPIClient

**Purpose:** implements `ChargingStationPort` against GoingElectric directly
(see `06-API-CONTRACT.md`; ADR-0019 — no proxy exists). The only module that
knows GoingElectric's HTTP shape; translates responses into `EVDomain` types
(`ChargingStation`, `ChargingDataObservation`) at the boundary so
GoingElectric's schema never leaks past this module. Also owns the local
24-hour-TTL station cache (`fetchedAt`/`expiresAt`) and the GoingElectric API
key read from build-time configuration (`Config/GoingElectric.xcconfig`,
git-ignored, never in source).

**Depends on:** Foundation, URLSession (no networking library — a single
direct-to-GoingElectric client has no need for a third-party HTTP layer at
this call volume), `EVCore`, `EVDomain`, `EVApplication`.

## EVDesignSystem

**Purpose:** shared SwiftUI building blocks: color/type/spacing/motion tokens,
locale-aware formatters (distance, energy, currency, duration — per
`DESIGN_QUALITY.md`), reusable components and controls, Liquid Glass surfaces,
and accessibility-identifier constants shared across feature modules and UI
tests. It also owns the generic `EVMapSheetShell`: map and sheet slots only,
rendered as a persistent bottom sheet on compact width or a leading Glass column
on regular-width iPad/macOS. The shell owns layout, not planning stages or domain
content (ADR-0026; inventory in `docs/ui/UI_COMPONENTS.md`).

**Depends on:** SwiftUI, `EVCore` (for unit types the formatters accept). Never
`EVDomain` — a formatter takes a `Distance`, not a `RouteSegment`; assembling
domain-shaped view data is the feature module's job, not the design system's.

## Feature modules — EVFeaturePlanning, EVFeatureTrip, EVFeatureLibrary, EVFeatureSettings

**Purpose:** one module per major screen area from `DESIGN_QUALITY.md`'s "Core
screens" (`Planning`, `Trip`/active navigation, `Library`, `Settings` incl. vehicle
profiles, country policies, tariffs). Each contains `@Observable` view models plus
SwiftUI views, with platform-specific view compositions (`00-OVERVIEW.md`).

Current map-first responsibilities are concrete rather than placeholders:

- `EVFeaturePlanning` owns `MapShellModel`'s stage/detent/viewport state,
  `PlanningMapLayer`, charging-station markers, and browse/search/route/edit/
  station-detail sheet content.
- `EVFeatureTrip` owns `ActiveTripModel` and the compact
  `NavigationSheetView`. It does not invent a next-maneuver value because
  `NavigationProgress` has no turn-by-turn field.
- `EVFeatureLibrary` owns `SavedRoutesModel`, `SavedRoutesView`, and
  `SavedRouteRow` for persisted plans.
- `EVFeatureSettings` owns `ProfileModel` and `ProfileSheetView` for vehicles,
  tariffs/country policies, and the saved-routes entry point. Navigation,
  Places, and History remain explicit unavailable sections until backing ports
  exist.

**Depends on:** SwiftUI, MapKit (`Map` view only, never `MKDirections` or
`MKLocalSearch` — those are adapter concerns), `EVCore`, `EVDomain`,
`EVApplication`, `EVDesignSystem`. `EVCore`/`EVDomain` were added in Slice 5
(ADR-0022) so views can render use-case results (`RouteCandidate`,
`ChargingStation`, `Distance`, …) directly instead of duplicating every
domain shape as an application-layer presentation type.

**Forbidden:** `EVPersistence`, `EVMapKitAdapters`, `EVChargingAPIClient` — a
feature module never talks to an adapter directly, only through use cases injected
via `EVApplication` port types.

## EVAppComposition

**Purpose:** the single module permitted to import every other module. Builds the
concrete adapter instances, injects them behind the `EVApplication` ports, creates
the shared `ActiveTripSession`, and hands fully-wired view models to feature
modules. `AppRootView` composes `EVMapSheetShell` and coordinates sibling feature
content from `MapShellModel.Stage` and `ActiveTripModel.state`; `ProfileComposer`
and `SavedRoutesComposer` follow the existing one-`PersistenceStore`, every-port
composition pattern. Contains no business logic — if a decision requires an `if`,
it likely belongs in a use case, not here.

**Depends on:** everything above.

## EVPlanner (app target)

**Purpose:** `@main` entry point, `Scene` selection (`WindowGroup`,
`DocumentGroup`/multi-window on macOS), Info.plist, entitlements, app icon. Calls
into `EVAppComposition` for everything else. Target-level build settings are in
`02-DEPENDENCY-RULES.md`'s enforcement section and `08-IMPLEMENTATION-SLICES.md`
Slice 0.
