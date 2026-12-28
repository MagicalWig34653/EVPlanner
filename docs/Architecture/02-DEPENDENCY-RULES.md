# Dependency Rules

Status: Accepted · Enforces `CLAUDE.md`: "Domain layer must not import SwiftUI,
UIKit, CarPlay, MapKit UI types, or provider SDKs" and "External charging and
routing providers are behind protocols/adapters."

## Allowed imports per module

| Module | May import | Must never import |
|---|---|---|
| `EVCore` | Foundation | anything else |
| `EVDomain` | Foundation, `EVCore` | SwiftUI, UIKit, AppKit, MapKit, **CoreLocation**, SwiftData, CarPlay, FoundationModels, URLSession-based networking |
| `EVApplication` | Foundation, `EVCore`, `EVDomain` | same list as `EVDomain` |
| `EVDesignSystem` | SwiftUI, `EVCore` | MapKit, SwiftData, `EVPersistence`, `EVDomain` |
| `EVFeature*` | SwiftUI, MapKit (`Map` view type only), `EVCore`, `EVDomain`, `EVApplication`, `EVDesignSystem` | `EVPersistence`, `EVMapKitAdapters`, `EVChargingAPIClient` (any adapter module) |
| `EVPersistence` | Foundation, SwiftData, `EVCore`, `EVDomain`, `EVApplication` (ports only) | SwiftUI, MapKit, other adapter modules |
| `EVMapKitAdapters` | Foundation, MapKit, CoreLocation, `EVCore`, `EVDomain`, `EVApplication` (ports only) | SwiftUI, SwiftData, other adapter modules |
| `EVChargingAPIClient` | Foundation, URLSession, `EVCore`, `EVDomain`, `EVApplication` (ports only) | SwiftUI, SwiftData, MapKit, other adapter modules |
| `EVAppComposition` | everything | — |
| `EVPlanner` (app target) | `EVAppComposition` only | any lower-layer module directly |

This table is the same upper bound encoded in
`scripts/check-imports.sh`: `EVDesignSystem` may declare only `EVCore` as a
package-target dependency; each of the four `EVFeature*` targets may declare
`EVCore`, `EVDomain`, `EVApplication`, and `EVDesignSystem`; adapter targets may
declare `EVCore`, `EVDomain`, and `EVApplication`; and only
`EVAppComposition` may declare every production target. A target may use fewer
than its listed dependencies.

Adapter modules (`EVPersistence`, `EVMapKitAdapters`, `EVChargingAPIClient`) never
import each other — an adapter that needs data from another adapter's concern goes
through a use case in `EVApplication`, which composes ports. This keeps every
adapter independently replaceable, per `ENGINEERING_BRIEF.md`'s "replaceable
directions provider" requirement.

## Why feature modules may import EVCore and EVDomain (ADR-0022)

Originally feature modules could see only `EVApplication` and
`EVDesignSystem` — a use case's return value was expected to cross into the
UI as some application-layer presentation shape. Slice 5 found this
unworkable in practice: `PlanTripUseCase` already returns
`RouteCandidate`/`ReachabilityEnvelope` (`EVDomain`) built from `Distance`/
`StateOfCharge` (`EVCore`), and a planning view has to render exactly those
values. The alternative — mirroring every consumed domain shape as a
duplicate `EVApplication` presentation DTO — doubles the model for no safety
benefit, since the dependency direction (UI → domain, never the reverse) was
never the risk `02-DEPENDENCY-RULES.md` is protecting against. `EVDomain`
still cannot import a feature module, so nothing about domain purity
changes. `EVDesignSystem` is unaffected and still must never import
`EVDomain` — a formatter takes a `Distance`, not a `RouteSegment`; assembling
domain-shaped view data stays the feature module's job.

The map-first shell preserves this rule. `EVMapSheetShell` is generic over map
and sheet `View` slots and understands only layout plus `EVSheetDetent`;
`MapShellModel.Stage`, route/station projections, and active-trip selection stay
in feature modules and `EVAppComposition` (ADR-0026).

## Why CoreLocation is banned from EVDomain specifically

It is tempting to treat `CLLocationCoordinate2D` as "just a struct" and use it
directly in domain types. Two consequences if that's allowed:

1. Domain unit tests would require importing CoreLocation, which is available in
   the simulator/device runtime but adds friction to plain `swift test` runs and
   subtly encourages CoreLocation-specific behavior (e.g. `CLLocationDistance`
   assumptions) to leak into pure math.
2. It would create an invisible dependency from "pure energy simulation" onto an
   Apple-specific location framework, contradicting the "replaceable directions
   provider" requirement — a hypothetical non-Apple routing adapter would still be
   forced to produce `CLLocationCoordinate2D` values.

`EVCore.Coordinate` is a plain `(latitude: Double, longitude: Double)` wrapper.
Adapters convert at the boundary; the conversion is a two-line extension in each
adapter module, not a shared dependency.

The current-origin flow is a concrete example: `EVApplication.LocationPort`
returns an `EVCore.Coordinate`, while `EVMapKitAdapters.CoreLocationAdapter`
alone imports CoreLocation and performs the one-shot read. It does not expose
`CLLocation`, heading, or a live update stream across the boundary (ADR-0027).

## Enforcement mechanism

Two layers:

1. **Structural (build-time, cannot be bypassed):** SPM target dependencies. A
   module that does not declare `MapKit`/`SwiftData` as reachable simply cannot
   `import` it — the build fails with "no such module." This is why the module
   split exists in the first place rather than a single target with a lint rule.
2. **System-framework imports (SPM cannot restrict these — they ship with the SDK,
   not as package dependencies):** `scripts/check-imports.sh`, run from
   `scripts/verify.sh` and therefore part of every `Definition of Done` check
   (`CLAUDE.md`: "Build and test via Xcode/xcodebuild. Treat compiler warnings as
   failures in CI."). The script `grep`s each module's source directory for
   `import SwiftUI` / `import UIKit` / `import AppKit` / `import MapKit` /
   `import CoreLocation` / `import SwiftData` / `import CarPlay` /
   `import FoundationModels` and fails if a forbidden module contains one. Created
   in Slice 0 (`08-IMPLEMENTATION-SLICES.md`).

## Composition root rule

`EVAppComposition` is intentionally the one place allowed to see everything. Any
business rule that ends up needing to live there instead of in a use case is a
signal the use case boundary was drawn wrong — treat it as a design smell to flag
in review, not a normal outcome.

## CarPlay and Foundation Models isolation

Both future modules (`EVCarPlay`, `EVIntelligence`) depend only on `EVApplication`,
never on `EVDomain` or `EVCore` directly, and are never depended on by any other
module. `PLATFORM_STRATEGY.md`'s isolation rule — "Removing the CarPlay target must
not affect iPhone, iPad, macOS, domain tests or planner behavior" — is upheld
structurally: deleting `EVCarPlay`'s target declaration from `Package.swift` and its
scene registration from `EVPlanner` is the entire removal, because nothing else
references it. See ADR-0015 for the one necessary exception (scene registration must
live in the app target, not a separate app target).
