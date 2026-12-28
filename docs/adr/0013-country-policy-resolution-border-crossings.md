# ADR-0013: Country Policy Resolution Per-Station, Not Per-Trip

Status: Accepted — validated in Slice 9 against real `CountryPolicyResolver`/
`ReverseGeocodingPort` code (see "Validation and deviations" below for what
changed during implementation and what remains open).

## Context

`docs/product/ACCEPTANCE_SCENARIOS.md`: "Given different preferred/excluded
providers in Germany and France, when a route crosses the border, then candidates
are evaluated under the applicable country's rules and the explanation names the
rule." `docs/product/PRODUCT_SPEC.md`: "Border crossings activate the applicable
country rules" and "A global default is used when no country override exists."
A trip may cross multiple borders (e.g. a long European road trip), so resolving
"the" country for a whole trip is not meaningful — the correct policy depends on
where each candidate charging station actually sits.

## Decision (proposed)

`CountryPolicyResolver.resolve(for: Coordinate) -> CountryChargingPolicy` runs
**per charging station**, not once per trip: reverse-geocode the station's
coordinate to an `ISOCountryCode` (via `EVMapKitAdapters`, cached per plan run to
avoid redundant geocoding calls for nearby stations), then look up the matching
`CountryChargingPolicy` from the plan's configured policy set, falling back to a
configured `fallbackBehavior` global default when no country-specific entry exists.
This resolution happens at pipeline stage 7 (constraint filtering,
`docs/Architecture/05-PLANNING-PIPELINE.md`), before a station is scored, and the
resolved policy is named in that station's `PlanExplanation.Fact`.

## Consequences (anticipated)

- Positive: a route crossing two borders naturally evaluates stations near each
  border under the correct country's rules independently — no special "border
  crossing" case needs to be detected explicitly; it falls out of resolving per
  station.
- Positive: the explanation requirement ("the explanation names the rule") is
  satisfied directly by attaching the resolved policy to the per-station fact
  already produced at that pipeline stage, not as a separate reporting pass.
- Risk to validate during Slice 9: reverse-geocoding every candidate station
  individually could be a meaningful number of `EVMapKitAdapters` calls per plan;
  the per-plan-run cache mitigates repeated lookups for stations in the same
  administrative area, but real-world corridor query result sizes (dozens of
  candidate stations) need to be checked against this before the ADR is confirmed
  Accepted — a coarser approach (resolve country once per geographic cluster of
  candidates) may be needed if this proves too slow.

## Alternatives considered

- **Resolve country once for the whole trip (origin or destination country).**
  Rejected: directly fails the border-crossing acceptance scenario — a station 5km
  past a border must use that country's policy regardless of where the trip started
  or ends.
- **Ask the user to declare which countries a trip crosses upfront.** Rejected:
  adds friction for no benefit — the route geometry already implies which countries
  are crossed; requiring manual declaration would be redundant and error-prone
  (a user could easily get it wrong on a long multi-country trip).

## Validation and deviations (Slice 9)

- **Reverse geocoding, validated.** A new `ReverseGeocodingPort`
  (`EVApplication`), implemented by `EVMapKitAdapters` via `CLGeocoder`,
  resolves a station's `ISOCountryCode`. `CountryPolicyResolver` itself stays
  pure (`EVDomain`, no I/O): it takes an already-resolved country and a
  configured policy set, returning the matching per-country policy or a
  configured `globalDefault` policy on no match.
- **Per-plan-run caching, validated with a tightened bound.** Reverse
  geocoding is cached by rounded coordinate within one corridor query, so
  stations at the same site never trigger a second lookup. The rounding
  precision was tightened from an initial ~11m to ~1.1m during review: a
  coarser key could conflate two distinct stations that happen to be close
  together but administratively on opposite sides of a border, applying one
  station's resolved country to the other. At ~1.1m this residual risk is
  reduced to requiring a border to run within about a meter of a charging
  site — accepted as vanishingly unlikely, not claimed as eliminated (doing
  so would mean no caching at all, defeating this ADR's own "cached per plan
  run" requirement).
- **`PlannerConstraint`'s own `.country`-scoped exclusions (Slice 7) are now
  genuinely active**, not just `CountryChargingPolicy.excluded` — a review
  round found the original activation only wired the policy-owned list,
  leaving Slice 7's pre-existing constraint-level country exclusions
  silently inert even after this ADR's resolver shipped. `ConstraintFilter`
  now checks both lists against each station's real resolved country.
- **Real-world corridor query sizes were not measured against live
  GoingElectric data** (Tier C smoke tests remain deferred, per Slice 4's
  existing gap) — the risk this ADR flagged (reverse-geocoding call volume
  for dozens of candidate stations per plan) is mitigated by the per-plan
  cache but not empirically confirmed against production-scale corridors.

## Update 2026-12-27

a station whose provider data states its country is not geocoded. Geocoding every corridor station was throttled by the system and failed the plan.
