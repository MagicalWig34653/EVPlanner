# ADR-0011: Stop Optimizer with Versioned Weighting Profiles

Status: Accepted — validated in Slice 8 against real `StopOptimizer` code and
fixture routes (see "Validation and deviations" below for what changed during
implementation and what remains open).

## Context

`docs/engineering/PRICING_PROVIDER_AND_POI_MODEL.md` requires: "The architect must
define normalized terms for driving time, charging time, monetary cost, detour,
reliability risk, provider preference and amenity fit. Avoid hidden magic
constants; version and test weighting profiles." `docs/product/PRODUCT_SPEC.md`
requires four route optimization modes: fastest, cheapest, balanced, fewest stops.
A tuning change to how these modes weigh their inputs must never silently change the
meaning of a `TripPlanRevision` created under the old weights (ADR-0006's
immutability guarantee would otherwise be violated in spirit, even if not in
mechanism).

## Decision (proposed)

Define `OptimizationProfile` as a data value (id, version, named weight
coefficients for each normalized term, normalization bounds), not a set of
constants embedded in `StopOptimizer`'s code. Ship four profiles —
`fastest`, `cheapest`, `balanced`, `fewestStops` — as versioned data.
`StopOptimizer` runs a label-correcting search over states
`(chargingStopCandidate, arrivalSoCBucket)`, scoring transitions by the weighted sum
of normalized terms defined in `docs/Architecture/05-PLANNING-PIPELINE.md` stage 11.
The `OptimizationProfile` actually used for a plan is frozen into that plan's
`TripPlanRevision` snapshot.

## Consequences (anticipated)

- Positive: profile weights can be tuned (e.g. after observing real trip outcomes)
  without touching `StopOptimizer`'s code, and without invalidating any existing
  `TripPlanRevision`'s stated meaning — old revisions keep referencing the profile
  version they were computed under.
- Positive: profile behavior is unit-testable purely as data — a test can assert
  "under `cheapest`, candidate A outranks candidate B" without needing to
  understand the search algorithm's internals.
- Risk to validate during Slice 8: state-space size (bucketed SoC × candidate count)
  must stay tractable for realistic long-distance routes; bucket granularity is a
  tunable parameter of the algorithm, not the profile data, and needs empirical
  tuning against fixture routes before this ADR can be marked Accepted with
  confidence.

## Validation and deviations (Slice 8)

- **State-space size, validated**: bucketing `arrivalSoC` in 5% steps
  (`socBucketStep`) keeps the label-correcting search tractable — at most 20
  buckets per candidate — and the search is a single forward pass (candidates
  are processed in ascending along-route order, so it's a DAG shortest path,
  not a general graph search), which stayed fast against every fixture route
  used in review.
- **`monetaryCost`/`providerPreference`/`amenityFit` are excluded from the
  cost sum entirely, not merely neutral.** `EffectivePriceResolver`/
  `CountryChargingPolicy`/`AmenityRanker` don't exist yet (Slices 9/12). A
  first implementation used a shared neutral constant for these three terms,
  but a second Codex review found this still let each profile's own
  (different) weight for those terms distort cross-profile stop-count
  comparisons with no real signal behind it — worse than omitting them. They
  remain real fields on `OptimizationProfile.Weights` for forward
  compatibility; Slice 9/12 must add them to the actual sum, not just fill in
  the constant.
- **Not yet implemented: freezing the profile into `TripPlanRevision`.**
  `TripPlanRevisionPayloadV1` (Slice 2/3) has no route/optimizer content field
  yet — Slice 2 deliberately scoped it to `vehicleProfileID`/`constraint`
  only, since the types an optimizer result needs didn't exist then. Slice 8
  only adds the optimizer itself and `PlanTripUseCase`; persisting a
  `TripPlanRevision` that actually freezes which `OptimizationProfile`
  produced a plan is unbuilt and remains open for whichever slice first
  persists a real trip plan with charging stops (Slice 9 or 10).
- **New, deliberate simplification found during implementation, not in the
  original decision**: `StopOptimizer` does not explore *how much* to charge
  at a stop — every selected stop charges to a fixed 80% target (or less, if
  arrival is already above it). A route whose only feasible completion needs
  a departure SoC above 80% is reported infeasible even though a real charger
  could go further. Dynamically choosing a per-stop target is real future
  work (`StopOptimizer.targetDepartureSoC`'s doc comment states this
  explicitly at the code level).

## Alternatives considered

- **Hardcoded weights per mode as `switch` cases in code.** Rejected direction:
  exactly the "hidden magic constants" the source requirement explicitly warns
  against; also un-versioned, so a code change would silently alter the meaning of
  historical plans.
- **User-adjustable weight sliders instead of four fixed profiles.** Not ruled out
  long-term, but out of scope for the profiles this ADR defines — the four named
  modes are the explicit product requirement; a slider UI would sit on top of the
  same `OptimizationProfile` data shape later without a data-model change.

## Update 2026-12-27

before the search, candidates are thinned per 10 km to those that can win (first, last, fastest, nearest to the route, unpriced, cheapest, most preferred; uncertain ones separately). Real corridors hold thousands of stations, which the pairwise search cannot finish.
