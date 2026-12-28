# EV Route Planning Pipeline

Status: Accepted for stages 1–8, Proposed for stages 9–12 (pending ADR-0011/0012/
0013/0014) · Module: `EVDomain` (pure stages), `EVApplication` (orchestration) ·
Source requirements: `docs/product/PRODUCT_SPEC.md` §"Route and traffic planning",
`docs/engineering/ENGINEERING_BRIEF.md` §"Algorithms to design"

## Orchestration

`PlanTripUseCase` (in `EVApplication`) calls each stage in order, passing ports
(`DirectionsPort`, `ChargingStationPort`, `PlaceSearchPort`) into otherwise-pure
`EVDomain` services. No stage mutates a previous stage's output — each returns a new
value, which keeps every stage independently unit-testable with fixture input and no
mocking of the *other* stages.

```
RouteRequest
  │
  ▼ (1–2) DirectionsPort.route(for:)
[RouteCandidate] (adapter has already segmented each route)
  │
  ▼ (3) SegmentEnergyEstimator.estimate(_:vehicle:)
[RouteSegment] (energy filled in)
  │
  ▼ (4) ReachabilityEnvelopeCalculator.envelope(_:startSoC:reserve:)
ReachabilityEnvelope (search window for charging stops)
  │
  ▼ (5) ChargingStationPort.stations(inCorridor:)
[ChargingStation] (raw, possibly multi-source)
  │
  ▼ (6) ChargingSiteIdentityResolver.resolve(_:)
[ChargingStation] (deduplicated, confidence-scored)
  │
  ▼ (7) ConstraintFilter.filter(_:against: PlannerConstraint, CountryChargingPolicy)
[ChargingStopCandidate] (feasible only)
  │
  ▼ (8) ChargingDurationEstimator.duration(_:curve:stationLimit:)
[ChargingStopCandidate] (duration attached)
  │
  ▼ (9) EffectivePriceResolver.resolve(_:tariffs:observations:)
[ChargingStopCandidate] (price attached)
  │
  ▼ (10) AmenityRanker.rank(_:requirements:placeSearch:)
[ChargingStopCandidate] (amenity score attached — feasible candidates only)
  │
  ▼ (11) StopOptimizer.optimize(_:profile: OptimizationProfile)
[ChargingStopPlan] (chosen stops, ordered)
  │
  ▼ (12) PlanExplanationBuilder.build(from: all prior stage facts)
PlanExplanation
  │
  ▼
TripPlanRevision (assembled by PlanTripUseCase, persisted via TripPlanRepository)
```

## Stage detail

**1. Directions.** `DirectionsPort` wraps `MKDirections` with a `departureDate`, so
the route request is already traffic-aware. For a request without intermediate
waypoints it sets `requestsAlternateRoutes = true`. MapKit exposes no intermediate-
waypoint API, so a request with waypoints is decomposed into sequential
origin→waypoint→…→destination calls with alternates disabled; the selected legs are
stitched into one candidate. Independent leg alternatives cannot be defensibly
matched into whole-route alternatives.

**2. Segmentation.** This is adapter-side mapping, not a second application
pipeline call site: `DirectionsResponseMapper` builds a `RouteSkeleton` and invokes
`RouteSegmentizer` before `DirectionsPort.route(for:)` returns. The polyline is
split at MapKit step boundaries and approximately 1 km sampling intervals. Every
segment receives the same route-average speed, `totalDistance / expectedTravelTime`.
MapKit steps expose no per-step time, speed, or road-class signal, so Slice 4 does
not claim that segment speed reflects road-type changes.

**3. Energy simulation.** Per segment, the implemented estimator interpolates the
speed-consumption curve, applies the temperature modifier and auxiliary load, and
adds an elevation term when data exists. Negative grade
contributes `recuperated` energy, capped by the vehicle's regenerative braking limit
(part of `EnergyModel`, not hardcoded). See Open Decision #1 (elevation data source)
in the plan — until resolved, `elevationDelta` is `nil` and the grade term is zero,
which the `EnergyEstimate.confidenceNote` states explicitly. Ambient temperature is
also currently absent; independent missing-elevation and missing-temperature notes
are composed with `"; "` rather than one masking the other.

**4. Reachability envelope.** Given start SoC and `PlannerConstraint.reserve`,
computes the along-route distance window within which a charging stop must occur
to avoid violating the reserve, accounting for cumulative energy from stage 3. This
window is the corridor search's *input*, not a separate feasibility check bolted on
after stations are found — stations outside the envelope are never queried.

**5. Corridor query.** `CorridorTiler` decomposes a route polyline into ordered,
overlapping `BoundingBox` tiles bounded by a configured maximum tile span.
`ChargingStationPort.stations(inCorridor:connectors:)` issues sequential bounding-
box requests, including bounded pagination, for each tile. The existing nearby
radius lookup remains available independently.

**6. Identity reconciliation and deduplication.** `ChargingSiteIdentityResolver`
first collapses observations sharing the same source and upstream station ID, then
groups records within 50m. Proximate records merge when their operator identities
match or their connector profiles overlap, producing `.verified` confidence for
multiple sources and `.singleSource` otherwise. Disagreement preserves the records
separately and downgrades them to `.uncertain`. **Phantom-charger protection**: a `.uncertain` station
can appear as an *alternative* but `StopOptimizer` (stage 11) refuses to select it as
the *only* feasible stop for a leg — if it's the sole candidate, the leg is flagged
infeasible with an explanation rather than silently routed through unverified data.
This implements the data-classification half of the "Phantom charger protection"
acceptance scenario; Slice 8's optimizer still owns selection refusal.

**7. Constraint filtering.** Connector compatibility (from `VehicleProfile`), the
resolved `CountryChargingPolicy` for the station's country (`CountryPolicyResolver`,
ADR-0013), `ExclusionRule`s (global and country-scoped), access restrictions,
opening hours at estimated arrival time, minimum power threshold. A station failing
any check is dropped here, before duration/price/amenity work is wasted on it.
`ConstraintFilter` now implements connector compatibility, access restrictions,
opening hours, minimum power, and global-scope exclusions. Country-scoped
exclusions remain inert until Slice 9's `CountryPolicyResolver` can resolve each
station's country.

**8. Charging duration.** Intersects `ChargingCurve` segments against
`min(vehicle DC limit, station limit)` across the candidate's SoC window
(`arrivalSoC` → target departure SoC), integrating power over the curve rather than
assuming a constant rate — this is what makes duration estimates realistic near
80–100% SoC where curves taper sharply.

**9. Price resolution.** See ADR-0012 (Proposed). `EffectivePriceResolver` checks
`PersonalTariff`s first (by `priority`, filtered by `countryScope` and `validity`),
falls back to `PriceObservation`, and returns a `range` instead of a point value
when inputs are incomplete — never fabricates a number. Every `EffectivePrice`
carries the `PlanExplanation.Fact` that justifies it.

**10. Amenity ranking.** Runs `PlaceSearchPort` queries only around candidates
already marked feasible by stage 7 — "Charger feasibility is evaluated before
amenity desirability" (`PRICING_PROVIDER_AND_POI_MODEL.md`). Distance beyond
`AmenityRequirement.maxWalkingDistance` excludes the amenity from scoring but never
excludes the station itself (amenities are a ranking input, not a hard filter,
unless `necessity == .required`).

**11. Stop optimization.** A label-correcting shortest-path search over states
`(chargingStopCandidate, arrivalSoCBucket)` — bucketing SoC (e.g. 5% steps) bounds
the state space while keeping the search admissible for practical route lengths.
Edge cost is the weighted sum of normalized terms defined by an
`OptimizationProfile` (ADR-0011): driving time, charging time, monetary cost,
detour distance, reliability risk (`1 - confidence`), provider-preference weight,
amenity fit. Four shipped profiles — `fastest`, `cheapest`, `balanced`,
`fewestStops` — differ only in weight vectors, never in code path. The profile
actually used is frozen into the resulting `TripPlanRevision`, so a later change to
a profile's weights never retroactively alters an existing plan's meaning.

**12. Explanation.** Every stage above already emits `PlanExplanation.Fact` values
as it runs (which country rule applied, why a station was excluded, which tariff
won, how amenity distance affected ranking). Stage 12 is not a new computation, only
an aggregation — this is why "Deterministic explanation for every selected stop and
replan" is achievable without a bolt-on natural-language pass: the facts already
exist as typed data.

## Replanning

`ReplanFromCheckpointUseCase` re-enters the same pipeline at stage 1, seeded with
the checkpoint's coordinate as `origin`, remaining `waypoints`, current `SoC`, and
`ActiveTrip.excludedStationIDs` merged into the constraint filter. The result is a
new `TripPlanRevision` with `parentRevisionID` set and `reason` set to
`.checkpointResume`, `.trafficReplan`, `.stationUnavailable`, `.amenityAdded`, or
`.socChanged` as appropriate — never a mutation of the active revision.

## Traffic materiality (ADR-0014, Proposed)

`TrafficReevaluationPolicy` polls `DirectionsPort` periodically during
`ActiveTrip.state == .driving`. A `TrafficReplanDecision.isMaterial` requires **all**
of:
- ETA delay exceeds both an absolute threshold (e.g. 5 minutes) **and** a relative
  threshold (e.g. 10% of remaining time) — using both prevents both "5 minutes on a
  10-hour trip" and "1 minute on a 15-minute leg" from triggering churn;
- **or** the current plan's feasibility is violated (a planned stop is closed/
  unreachable) **or** a planned stop's `ChargingSiteIdentity` was invalidated
  upstream.

Thresholds are fields on `TrafficReevaluationPolicy`, not literals in the decision
function, so they are versioned and covered by the "Schwellwert-Szenarien, kein
Flattern" tests in `08-IMPLEMENTATION-SLICES.md` Slice 11 without touching the
policy's code.

## Country policy resolution (ADR-0013, Proposed)

`CountryPolicyResolver.resolve(for: Coordinate) -> CountryChargingPolicy` reverse-
geocodes the station's country (via `EVMapKitAdapters`, at plan time, cached) and
looks up the matching `CountryChargingPolicy` from the plan's configured set,
falling back to `fallbackBehavior` (a global default policy) when no country-
specific entry exists. Border crossings are handled naturally because resolution
happens per-station, not once per trip — two stations 5km apart on either side of a
border can resolve to different policies, and each does so independently, with the
applied policy named in that station's `PlanExplanation.Fact`.

## Cross-references

Types produced/consumed by this pipeline: `03-DOMAIN-MODEL.md`. Corridor query
contract against GoingElectric: `06-API-CONTRACT.md`. Test strategy per stage:
`07-TESTING-STRATEGY.md`.
