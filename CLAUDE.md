# Repository Instructions

## Mission
Build a production-grade native EV route-planning and navigation app for iPhone, iPad, and Mac, with CarPlay deferred to a later entitlement-gated phase using Xcode, Swift, SwiftUI, MapKit, Core Location, and the CarPlay framework.

## Non-negotiable product behavior
- A route and active trip are durable domain objects, not disposable screen state.
- After a charging stop, the user can resume or recalculate the remaining trip without re-entering origin, destination, vehicle, or preferences.
- Never silently invent a charger. Every planned station must have provenance, freshness, coordinates, connector data, and validation state.
- Provider and roaming preferences are explicit, country-scoped constraints with visible explanations.
- Charging prices and personal tariff overrides are versioned inputs to planning, never hidden UI-only values.
- Traffic-aware replanning must recalculate energy, charging stops, costs and arrival SoC.
- Amenity/POI requests may add waypoints or constrain charger ranking without losing trip context.
- Cross-device planning is local-first and conflict-safe; an active trip is never silently overwritten by sync.
- AI may interpret or explain requests but deterministic domain use cases remain authoritative.
- If station data is uncertain or conflicting, surface uncertainty and offer alternatives.
- Navigation must degrade safely when network or provider data is unavailable.

## Agent responsibilities
- Architecture and code-structure decisions are recorded as ADRs in docs/adr.
- Feature implementation is delegated in small vertical slices.
- Every non-trivial diff must be reviewed by the `codex:codex-rescue` agent before merge (or `/code-review`).
- The reviewer must not modify code during the first pass; it returns findings with severity and file/line references.

## Engineering constraints
- Native Swift and SwiftUI; avoid non-Apple cross-platform UI frameworks.
- Share domain and application logic across iPhone, iPad, and macOS, while allowing platform-specific presentation and commands.
- CarPlay code must remain in an optional adapter/target and must not be required for core builds.
- Swift Concurrency with strict concurrency checking.
- Prefer value types and explicit state machines for trip/navigation state.
- Domain layer must not import SwiftUI, UIKit, CarPlay, MapKit UI types, or provider SDKs.
- External charging and routing providers are behind protocols/adapters.
- Persist active trip, route plan/revisions, vehicle profile, charging-session checkpoint, provider-data provenance, country policies and personal tariffs.
- Keep cloud sync behind `TripSyncService`; support local storage and export/import before CloudKit is available.
- No secrets in the app bundle or repository, **except** the GoingElectric API
  key, whose current usage terms require direct on-device access rather than a
  server-side proxy (see `docs/adr/0019-direct-device-goingelectric-access-no-proxy.md`).
  That exception is scoped to GoingElectric only, configured via a git-ignored
  `Config/Secrets.xcconfig` (see
  `docs/adr/0021-secrets-configuration-via-config-secrets-xcconfig.md`), and
  does not extend to any other credential without an equivalent documented
  ADR.
- Server-side credentials and aggregation logic belong behind a backend
  boundary, **except** GoingElectric access (ADR-0019 — no backend exists for
  it). Any future provider integration defaults back to this rule unless it
  documents its own equivalent exception.
- Build and test via Xcode/xcodebuild. Treat compiler warnings as failures in CI.

## Definition of done
A slice is done only when:
1. Acceptance criteria are demonstrably satisfied.
2. Unit tests cover domain behavior and edge cases.
3. Integration tests cover adapter contracts where practical.
4. UI has accessibility identifiers and VoiceOver labels.
5. iPhone, iPad, and Mac behavior has been considered; platform-specific deviations are intentional.
6. Persistence migration impact is addressed.
7. Privacy/security implications are documented.
8. `xcodebuild` succeeds for the relevant scheme and destination.
9. Codex review has no unresolved critical/high findings.

## Workflow
1. Read product spec and open ADRs.
2. Produce a short implementation plan.
3. Implement the smallest coherent vertical slice.
4. Run formatting, build, and tests.
5. Ask Codex for a read-only review.
6. Fix accepted findings and rerun checks.
7. Update docs and task status.
8. Commit the completed slice immediately — do not leave verified work uncommitted at the end of a session.
