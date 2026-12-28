# Roadmap Seed (Architect must refine)

## Phase 0 — Foundation without paid membership
- Create Xcode multiplatform project and local signing setup.
- MapKit directions/search spike on iPhone, iPad and Mac.
- Charging-data source evaluation and legal/API constraints.
- Decide minimum OS and Xcode versions.
- Compare single multiplatform target with separate iOS/macOS targets.
- Establish design-system and accessibility quality gates.

## Phase 1 — Domain walking skeleton
- Vehicle profile and deterministic energy model.
- Route and station fixture models.
- Basic planner with synthetic data.
- TripPlan/Revision/ActiveTrip state machines and local persistence restoration.
- Country provider policy, tariff and amenity domain models.

## Phase 2 — Apple-native planning experience
- iPhone planning flow.
- iPad split-view planning workspace.
- macOS sidebar/map/itinerary/inspector workspace.
- Shared design system, formatting and error-state patterns.
- MapKit route adapter and route alternatives.

## Phase 3 — Charger intelligence
- Charging-source adapter: fixture/mock-backed during development, then the
  direct GoingElectric client (`docs/adr/0019-direct-device-goingelectric-access-no-proxy.md`
  supersedes the "thin backend" this line originally specified).
- Candidate filtering and first stop optimizer.
- Station provenance, confidence and explanations.
- Route comparison and station replacement.
- Traffic-aware route requests and material replan policy.
- Country-specific provider rules and personal tariff cost engine.
- Amenity-aware charger/waypoint search.

## Phase 4 — Continuity and active navigation
- Charging checkpoint flow.
- Resume after relaunch.
- Replan from current location/SoC.
- Station exclusion and alternative selection.
- Local-first route library, export/import and synchronization abstraction.
- Simulated multi-device conflict handling before CloudKit capability.

## Phase 5 — Cloud continuity and reliability beta
- Enable private CloudKit sync when Developer Program capabilities are available.
- Multi-device route/revision/conflict testing.
- Price freshness, currencies and incomplete-cost ranges.

## Phase 5b — Reliability beta
- Provider reconciliation.
- Stale/conflicting data handling.
- Offline/failure modes.
- Privacy controls, performance and battery tests.
- Distribution preparation after Developer Program enrollment.

## Phase 6 — Deferred CarPlay
- Request navigation entitlement after the core app is demonstrably functional.
- CarPlay Simulator spike and target creation.
- CPMapTemplate/navigation session integration.
- Charge-stop actions and reconnect restoration.
- Ensure the target remains a thin adapter over existing use cases.


## Phase 7 — Future intelligence and interoperability
- Apple Foundation Models intent parsing and typed tool calls.
- Deterministic validation and explanation UX.
- Evaluate MCP server only for a concrete external integration.
