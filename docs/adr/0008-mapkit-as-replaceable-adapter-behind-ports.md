# ADR-0008: MapKit as a Replaceable Adapter Behind Ports

Status: Accepted

## Context

`docs/engineering/ENGINEERING_BRIEF.md` states the key architectural boundary
explicitly: "Apple routing is an input to the product, not the EV planner itself,"
and requires the architecture to support "a replaceable directions provider if
MapKit output is insufficient for a specific calculation." `CLAUDE.md` requires
external routing/charging providers to sit "behind protocols/adapters." MapKit is
still the mandated primary integration (`ENGINEERING_BRIEF.md`: "MapKit for maps,
local search, geocoding, route geometry, and baseline directions").

## Decision

`EVApplication` defines `DirectionsPort`, `PlaceSearchPort`, and `LocationPort` as
protocols expressed entirely in `EVDomain`/`EVCore` types (never `MKRoute`,
`MKDirections.Response`, `CLLocationCoordinate2D`, etc.). `EVMapKitAdapters` is the
only module implementing them against MapKit/CoreLocation today. The EV energy
simulation (`docs/Architecture/05-PLANNING-PIPELINE.md` stages 2–3) operates on
`EVDomain.RouteSegment`/`Polyline`, derived from MapKit's geometry but never
depending on MapKit's types beyond the adapter boundary — Apple's route geometry is
one *input* to an independent energy simulation, not the simulation itself.

## Consequences

- Positive: a future non-MapKit directions provider (e.g. if MapKit's output proves
  insufficient for a specific market or calculation) is a new `DirectionsPort`
  implementation with zero changes to `EVDomain` or the planning pipeline.
- Positive: the planning pipeline's energy math is testable with synthetic
  `RouteSegment` fixtures with no MapKit/simulator dependency at all
  (`docs/Architecture/07-TESTING-STRATEGY.md`), which is what makes Slice 1
  (`EVCore`/`EVDomain` energy math) buildable and testable before any adapter exists.
- Negative: `MKRoute`'s richer metadata (step-by-step maneuver instructions, road
  names) must be explicitly carried through the `DirectionsPort` contract if the
  navigation UI needs it — the port cannot just "pass through" whatever MapKit
  happens to provide, or the boundary leaks. Addressed by defining
  `RouteSegment`/`RouteCandidate` with the fields navigation actually needs (Slice 4
  is where this gets validated against a real MapKit response).
- Negative: adapter contract tests (`docs/Architecture/07-TESTING-STRATEGY.md`)
  cannot fully mock MapKit's network-backed behavior; they instead test the
  adapter's *mapping* logic against captured fixture responses, leaving a smaller
  gap covered only by manual simulator spot-checks.

## Alternatives considered

- **Let `MKRoute`/`MKDirections` types flow directly into `EVDomain`.** Rejected
  outright: violates `CLAUDE.md`'s domain-layer import restriction and directly
  contradicts `ENGINEERING_BRIEF.md`'s explicit "Apple routing is an input, not the
  EV planner itself" framing.
- **Build a directions abstraction only if/when a second provider is actually
  needed (YAGNI).** Rejected: the cost of the port abstraction here is small (one
  protocol, one adapter module) and `ENGINEERING_BRIEF.md` explicitly asks for this
  boundary now, not deferred — it is also what keeps the energy-simulation domain
  logic testable without MapKit from Slice 1 onward, which is a benefit realized
  immediately, not only if a second provider ever appears.
