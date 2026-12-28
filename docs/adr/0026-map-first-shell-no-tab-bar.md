# ADR-0026: Map-First Shell Without a Tab Bar

Status: Accepted

## Context

The previous application root composed planning and active-trip screens in a
`TabView`, while planning itself was a form-like canvas. That structure made the
map one destination among several and kept configuration visible before it was
needed. `docs/ui/UI_VISION.md` instead makes the map the permanent interaction
surface: destination first, route details second, and configuration only when the
current task calls for it.

The new shell must adapt to substantially different window shapes without moving
route, charging-station, or navigation knowledge into a shared visual component.
It also needs an explicit owner for browsing/search/route/detail presentation
state; sheet geometry alone is not that state.

## Decision

Remove the root `TabView`/dashboard structure and compose the app through
`EVMapSheetShell`.

`EVMapSheetShell` lives in `EVDesignSystem` and is generic over a map slot and a
sheet slot. It knows only how to arrange those views and bind an `EVSheetDetent`.
It does not import `EVDomain` and has no knowledge of routes, stations, planning,
or active trips. ADR-0022's boundary is therefore unchanged: feature modules may
project domain values into UI, while the design system remains generic and
`EVCore`-only at the package-dependency level.

Feature modules own task-specific views and presentation models. In particular,
`EVFeaturePlanning.MapShellModel` owns the `Stage` state machine
(`browsing`, `searching`, `routePreview`, `editingRoute`, and
`stationDetail(ChargingSiteID)`), the selected sheet detent, camera-region
bookkeeping, and the debounced viewport search trigger. The generic shell does not
own or infer those stages.

`EVAppComposition.AppRootView` remains responsible for composition across feature
boundaries. It supplies `PlanningMapLayer` to the map slot and selects planning,
station-detail, profile/library, or navigation content from
`MapShellModel.Stage` and `ActiveTripModel.state`. No feature module imports a
sibling feature module to perform that coordination.

On compact-width iPhone layouts, the shell uses a persistent, non-dismissible
SwiftUI sheet with named detents and background interaction enabled. On
regular-width iPad layouts and on macOS, it uses a leading 380-point Glass column
beside the map. The macOS layout choice is the shell's only platform conditional.

## Consequences

- The map remains visible and interactive while planning and navigation content
  changes; there is no permanent tab bar or dashboard.
- The same feature content can be hosted in an iPhone bottom sheet or an
  iPad/macOS leading column without duplicating route/station logic.
- Shell layout and feature navigation state can evolve independently because
  `EVMapSheetShell` does not interpret `MapShellModel.Stage`.
- Cross-feature switching is explicit in the composition root. This adds
  composition code to `AppRootView`, but preserves sibling-feature isolation and
  keeps business logic in use cases/models.
- A persistent SwiftUI sheet is itself a presentation host. Additional sheets,
  such as Profile, must be presented from within its sheet content; attaching a
  second sibling `.sheet()` to the shell did not present reliably.

## Alternatives considered

- **Keep `TabView` and make Planning the default tab.** Rejected: the map would
  remain one destination among persistent top-level destinations, contrary to the
  map-first interaction model.
- **Put route/station stages inside `EVMapSheetShell`.** Rejected: that would make
  `EVDesignSystem` domain-aware and violate the reusable boundary protected by
  ADR-0022.
- **Use a bottom sheet on every device class.** Rejected: a leading column uses
  regular-width iPad and macOS space without obscuring the map and lets the same
  sheet content remain visible alongside it.
