# UI Component Inventory

Status: Current for the map-first shell refactor. Feature previews and screenshots
remain pending; see `PREVIEW_MATRIX.md`.

## EVDesignSystem

### Shell and surfaces

| Component | Purpose |
|---|---|
| `EVMapSheetShell` | Generic `sidebar`, full-bleed `map`, and contextual `inspector` slots plus an inspector-presentation binding. Compact width switches sidebar/inspector inside the persistent bottom sheet; regular-width iPad/macOS uses `NavigationSplitView` plus a native trailing inspector. |
| `EVSheetDetent` | Named compact, medium, and expanded sheet heights shared by the shell and feature presentation state. |
| `EVGlassContainer` | Liquid Glass container with a Reduce Transparency material fallback. |

### Controls

| Component | Purpose |
|---|---|
| `EVSearchField` | Submit-triggered Maps-style search field with clear action. Profile presentation is intentionally separate from the field. |
| `EVMapControlButton` | 44-point circular Glass control for chrome that floats directly over the map. |
| `EVMapControlMenu` | Domain-agnostic circular Glass menu for Standard/Hybrid base style plus an independent traffic toggle. |
| `EVProminentActionButton` | Full-width primary or secondary Glass action, including the route-summary “Go” action. |

### Content components

| Component | Purpose |
|---|---|
| `EVSummaryRow` | Accessible label/value summary line for route and navigation facts. |
| `EVMetric` / `EVMetricStrip` | Compact, individually labelled navigation metrics in one horizontal strip. |
| `EVDisclosureRow` | Generic title/subtitle/chevron content for profile and saved-route navigation rows. |
| `EVUnavailableSection` | Honest placeholder for a vision section that has no backing port or use case. |
| `EVPlaceRow` | Compact Maps-style title/subtitle/icon row; callers choose interactivity so an unavailable destination never implies a working action. |
| `EVMapMarkerPill` | Tappable close-zoom station label with provider name, resolved price or honest unavailable-price text, and a category symbol/shape/color treatment. `EVMapMarkerStyle` supplies the domain-neutral six-category visual vocabulary shared with cluster badges. |
| `EVMapClusterBadge` | 44-point wide-zoom station-count control. It carries the deterministic representative station's category through symbol and color; the feature layer owns the zoom-on-selection behavior. |
| `EVQuickAccessChip` | 44-point-minimum compact place shortcut with title, optional subtitle, and explicit interactive or unavailable semantics. Browse uses a horizontal Home/Work/Favorites/More row whose current instances remain honest noninteractive placeholders. |

### Tokens and identifiers added for the shell

| Surface | Purpose |
|---|---|
| `Motion` | Reduce Motion-aware sheet-transition and in-place state-change animations. |
| `Radius.sheet` | Shared 28-point radius for sheet/leading-column Glass surfaces. |
| `SemanticColor.marker*` | Six semantic station-marker tints, always paired with distinct shape and symbol cues. |
| `EVAccessibilityID.Shell`, `.Profile`, `.Library`, `.Navigation` | Stable, localized-text-independent identifiers for shell and new feature UI tests. |

`EVDesignSystem` imports SwiftUI and depends only on `EVCore`; none of these
components accepts `EVDomain` route, station, plan, or trip types.

## Feature UI

### EVFeaturePlanning

| View | Purpose |
|---|---|
| `PlanningMapLayer` | Renders route polylines, native `UserAnnotation()`, viewport callbacks, and `StationAnnotationBuilder`'s zoom-dependent cluster, pin, labeled-pill, and dot station annotations; native `.mapControls` supply `MapUserLocationButton`, `MapCompass`, and `MapScaleView`. |
| `ChargingStationMarker` | Selectable icon or dot station annotation with six categories encoded redundantly by shape, SF Symbol where space permits, and color. |
| `BrowseSheetView` | Destination search with a generic profile-button slot, a horizontally scrolling Home/Work/Favorites/More chip row with honest unset states, recent destinations, a zoom-in hint beyond the 100 km search cap, and a generic saved-routes slot filled by the composition root. |
| `SearchResultsSheetView` | Origin/destination results plus loading, empty, and error states. |
| `RouteSummarySheetView` | One selected optimization profile's route facts and Go/save/edit/share actions. |
| `RouteEditSheetView` | Expanded route editing surface for alternatives, vehicle, stops, and available rule summaries. |
| `StationDetailSheetView` | Selected-station details, disclosure/source information, connectors, amenities, and a real resolved personal-tariff price when available; the add-to-route action remains hidden when no use case is supplied. |
| `VehicleCompactRow` | Compact vehicle, state-of-charge, and estimated-range row that opens vehicle/profile detail. |

`MapShellModel` owns the stage/detent/camera/debounced-viewport state behind these
views; it is not a design-system shell responsibility. `ChargingStationSharedHelpers.swift`
contains only `ChargingStationConfidenceBadge` and the still-used disclosure and
connector localization extensions; the former `ChargingStationRow` no longer
exists.

### EVFeatureTrip

| View | Purpose |
|---|---|
| `NavigationSheetView` | Compact active-trip status, remaining-time/ETA/range metrics, next-stop/arrival-SoC summaries, and trip actions. It deliberately shows no next maneuver because `NavigationProgress` supplies no turn-by-turn data. |

### EVFeatureSettings

| View | Purpose |
|---|---|
| `ProfileSheetView` | `NavigationStack` index pushing separate Vehicles, Charging & Tariffs, Navigation, Saved Routes, Saved Places, and App Settings screens. Navigation edits optimization/minimum-SoC/minimum-power/toll/highway preferences; App Settings edits map defaults and shows version, system-settings behavior, and attribution. Saved Places is an honest empty state. |

### EVFeatureLibrary

| View | Purpose |
|---|---|
| `SavedRoutesView` | Loading/error/empty/list states for persisted trip plans. |
| `SavedRouteRow` | Open/start/delete affordances for one persisted plan. When its head revision is available, the subtitle shows real stop count and travel time; otherwise it retains the date-and-status fallback. `TripPlan` has no route-name or destination field, so the row does not invent one. |

## Accessibility and presentation integration findings

Three issues were reproduced with a live XCUITest accessibility-tree dump and
fixed during integration:

1. Applying `.accessibilityIdentifier` to a composite SwiftUI view without
   `.accessibilityElement(children: .contain)` can collapse descendant identifiers
   into the ancestor's identifier. `EVMapSheetShell` and `EVSearchField` now
   preserve their child elements explicitly.
2. `EVMapControlButton` originally had no identifier parameter and inherited a
   container identifier. It now requires an explicit identifier and exposes one
   queryable button accessibility element.
3. A second sibling `.sheet()` attached to a view whose internal persistent sheet
   is already presented did not reliably appear. The profile presentation is now
   attached inside the shell's sheet content, making it a sheet-from-sheet flow.

The deterministic UI-test golden path checks `Shell.map`,
`Shell.sheetContainer`, `Shell.searchField`, and `Shell.profileButton`, then taps
the profile control and checks `Profile.container`; it does not depend on visible
localized strings or live MapKit search.
