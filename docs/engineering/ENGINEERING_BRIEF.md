# Engineering Brief for the Architecture Agent

**Note (post-architecture-phase amendment):** the "Backend decision" section
below and every requirement that assumes a backend proxy for charging data
(line 19's "backend aggregator," line 85's "likely target is B," line 108's
"Backend tokens never shipped to client") are **superseded for GoingElectric
specifically by `docs/adr/0019-direct-device-goingelectric-access-no-proxy.md`**
— GoingElectric's current API usage terms require direct on-device access, not
a proxy. This brief is otherwise kept as originally written (it was the input
to the architecture phase, not something to silently rewrite); read ADR-0019
for the current decision and its reasoning, not this section.

## Required platform integrations
- SwiftUI for iPhone, iPad and macOS application UI.
- UIKit or AppKit bridging only where required by MapKit or platform APIs.
- MapKit for maps, local search, geocoding, route geometry, and baseline directions.
- Core Location for location and navigation updates.
- CarPlay is deferred and must be isolated behind an optional future target/adapter.
- Local-first persistence with an ADR comparing SwiftData/manual CloudKit synchronization, migration, testability, conflicts and durability.
- MapKit traffic-aware route requests and a navigation reevaluation policy.
- Local search/POI adapters for amenity-aware stop discovery.
- Background execution and location modes only where justified and App Review-compliant.

## Important architectural boundary
Apple routing is an input to the product, not the EV planner itself. The architecture must support:
- Apple route geometry plus independent energy simulation.
- A replaceable directions provider if MapKit output is insufficient for a specific calculation.
- Multiple charging-data sources and conflict resolution.
- A backend aggregator without making the mobile domain dependent on its transport schema.

## Domain concepts that must be modeled
- VehicleProfile
- EnergyModel
- ChargingCurve
- ConnectorCapability
- RouteRequest
- RouteCandidate
- RouteSegment
- EnergyEstimate
- ChargingStation
- ChargingSiteIdentity
- ChargingDataObservation
- ChargingStopCandidate
- ChargingStopPlan
- TripPlan
- ActiveTrip
- TripCheckpoint
- NavigationProgress
- PlannerConstraint
- ProviderPreference
- ExclusionRule
- DataConfidence
- PlanExplanation
- TripPlanRevision
- SyncMetadata
- CountryChargingPolicy
- PriceObservation
- PersonalTariff
- EffectivePrice
- AmenityRequirement
- AmenityObservation
- TrafficReplanDecision

## Algorithms to design
- Segment energy estimate.
- Reachability envelope.
- Route-corridor charger query.
- Charger identity reconciliation and deduplication.
- Constraint filtering.
- Stop optimization using a graph/search strategy.
- Charging-duration estimate from charging curve and station limit.
- Reliability/confidence scoring.
- Incremental replan from current progress.
- Traffic-triggered materiality decision.
- Country-scoped provider-policy resolution.
- Effective tariff and total-trip cost calculation.
- Amenity-aware charger and waypoint ranking.

## State consistency requirements
- The active trip owns canonical navigation state.
- iPhone, iPad and Mac scenes observe compatible projections of the same trip model.
- A future CarPlay scene observes the same trip session through application-layer interfaces.
- UI dismissal or CarPlay disconnection must not destroy route state.
- Persist state transitions atomically.
- Local saves must succeed independently of cloud state.
- Remote edits must never silently replace an active trip revision.
- Every replan references the prior plan and records a reason.

## Backend decision
Produce an ADR comparing:
A. Device-only MVP using MapKit plus one charger source.
B. Thin backend proxy/aggregator.
C. Full routing/charging backend.

The likely target is B because credentials, source normalization, caching, observability, and provider reconciliation should not be embedded in the client. The agent must validate this assumption.

## Testing strategy required
- Pure Swift unit tests for energy and charging math.
- Property-based or generated tests for invariants where practical.
- Golden fixtures for provider normalization.
- State-machine transition tests.
- Persistence restoration tests.
- Route-replan and traffic scenario tests.
- Multi-device sync/conflict simulation tests.
- Currency, tariff validity and fee calculation tests.
- Country-border provider-rule tests.
- Amenity radius and opening-hours tests.
- Structured AI intent validation tests when that phase begins.
- UI tests for critical trip creation/resume flows.
- macOS menu, window, keyboard and pointer interaction tests.
- Future CarPlay Simulator/manual test matrix after entitlement work begins.
- Fault injection: no network, stale data, provider timeout, coordinate mismatch, station removed, location jump.

## Privacy/security
- Minimize and clearly disclose location retention.
- Separate recent destinations from analytics.
- Opt-in diagnostics for route/station failures.
- Backend tokens never shipped to client.
- Validate all remote payloads.
- Define data deletion and retention behavior.
