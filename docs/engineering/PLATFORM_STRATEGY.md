# Platform Strategy

## Current constraint

The project begins without paid Apple Developer Program membership. Development therefore targets simulator and local-device workflows first. Distribution, TestFlight, managed capabilities, iCloud production use, and CarPlay entitlement work are deferred until membership is available.

## Target matrix

### Phase A — first-class targets
- iPhone app: trip creation, active route, charging checkpoints, resume and replan.
- iPad app: split-view route workspace, map plus itinerary, detailed station comparison.
- macOS app: planning workstation with keyboard, pointer, menus, inspector panels, multiwindow support and export/share workflows.

### Phase B — entitlement-independent hardening
- shared trip persistence abstraction
- deterministic planner and provider adapters
- cross-device-compatible data model
- navigation progress and interruption recovery
- comprehensive accessibility, localization and performance work

### Phase C — Developer Program features
- distribution and TestFlight
- private CloudKit synchronization after a dedicated local-first/conflict ADR
- production push/background capabilities if justified
- CarPlay navigation entitlement request and CarPlay target

## Xcode project recommendation

Use one Xcode project or workspace with:
- `EVPlannerDomain` Swift package
- `EVPlannerApplication` Swift package
- `EVPlannerInfrastructure` Swift package
- `EVPlannerDesignSystem` Swift package
- `EVPlannerApp` multiplatform SwiftUI target or separate iOS/macOS app targets
- platform-specific feature composition under `Platforms/iOS`, `Platforms/iPadOS`, and `Platforms/macOS`
- optional future `EVPlannerCarPlay` target

The architect must explicitly compare a single multiplatform app target against separate iOS and macOS targets. Prefer shared feature code, not a lowest-common-denominator user interface.

## macOS product role

The Mac app is not merely an enlarged iPad screen. It should optimize planning work:
- sidebar for saved vehicles, trips and favorites
- central map workspace
- itinerary or route alternatives in a table/list
- inspector for station provenance, charging curve and cost assumptions
- toolbar actions and native menus
- keyboard shortcuts and command palette-style discoverability
- drag and drop for waypoint reordering
- multiple planning windows where useful
- route library synchronization to iPhone/iPad plus provider-neutral export/import fallback

## CarPlay isolation rule

No domain model may import CarPlay. The future CarPlay target observes the same `ActiveTripSession` and invokes application use cases. Removing the CarPlay target must not affect iPhone, iPad, macOS, domain tests or planner behavior.
