# Map-First UI Preview Matrix

Status: the established feature views retain preview coverage, the new
design-system components have dedicated state previews, and pushed Profile
destinations retain the gaps marked below. Visual verification on iPhone/iPad
and DE/EN screenshot capture also remain pending. A ✅ in "Preview code" means a
`#Preview` block exists and the module builds; it is not evidence the view has
been visually inspected.

| Feature view file | Preview code | Light | Dark | `.accessibility3` | iPhone visual check | iPad visual check | DE screenshot | EN screenshot | Empty/loading/error states |
|---|---|---|---|---|---|---|---|---|---|
| `EVFeaturePlanning/Views/Map/PlanningMapLayer.swift` | ✅ | ✅ | ✅ | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | ✅ (empty map; native user annotation/map controls remain present) |
| `EVFeaturePlanning/Views/Map/ChargingStationMarker.swift` | ✅ | ✅ | ✅ | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | n/a (stateless) |
| `EVDesignSystem/Components/EVMapClusterBadge.swift` — cluster | ✅ | ✅ | ✅ | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | ✅ (preferred-provider and restricted-access examples) |
| `EVDesignSystem/Components/EVMapMarkerPill.swift` — labeled with price | ✅ | ✅ | ✅ | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | ✅ (resolved-price example) |
| `EVDesignSystem/Components/EVMapMarkerPill.swift` — labeled unavailable price | ✅ | ✅ | ✅ | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | ✅ (explicit unavailable-price example) |
| `EVFeaturePlanning/Views/Map/ChargingStationMarker.swift` — icon-only pin | ✅ | ✅ | ✅ | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | n/a (stateless; covered by the shared marker preview) |
| `EVDesignSystem/Components/EVQuickAccessChip.swift` — configured/actionable | ✅ | ✅ | ✅ | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | ✅ (subtitle plus action) |
| `EVDesignSystem/Components/EVQuickAccessChip.swift` — unavailable/not set up | ✅ | ✅ | ✅ | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | ✅ (no action; no subtitle) |
| `EVFeaturePlanning/Views/Rows/VehicleCompactRow.swift` | ✅ | ✅ | ✅ | ✅ | ⬜ | ⬜ | ⬜ | ⬜ | ✅ (no range known) |
| `EVFeaturePlanning/Views/Sheet/BrowseSheetView.swift` | ✅ | ✅ | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | ✅ (unset Home/Work/Favorites/recents; saved-routes slot) |
| `EVFeaturePlanning/Views/Sheet/SearchResultsSheetView.swift` | ✅ | ✅ | ✅ | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | ✅ (idle + loaded); loading/error not previewed |
| `EVFeaturePlanning/Views/Sheet/RouteSummarySheetView.swift` | ✅ | ✅ | ✅ | ✅ | ⬜ | ⬜ | ⬜ | ⬜ | n/a (always loaded when shown) |
| `EVFeaturePlanning/Views/Sheet/RouteEditSheetView.swift` | ✅ | ✅ | ✅ | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | ✅ (with/without vehicle+alternatives) |
| `EVFeaturePlanning/Views/Sheet/StationDetailSheetView.swift` | ✅ | ✅ | ✅ | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | ✅ (verified vs. uncertain confidence) |
| `EVFeatureTrip/Views/NavigationSheetView.swift` | ✅ | ✅ | ✅ | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | ✅ (active + noActiveTrip); failed not previewed |
| `EVFeatureSettings/Views/ProfileSheetView.swift` — index | ✅ | ✅ | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | ✅ (populated fixture) |
| `EVFeatureSettings/Views/ProfileSheetView.swift` — Vehicles | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ |
| `EVFeatureSettings/Views/ProfileSheetView.swift` — Charging & Tariffs | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ |
| `EVFeatureSettings/Views/ProfileSheetView.swift` — Navigation | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ |
| `EVFeatureSettings/Views/ProfileSheetView.swift` — Saved Routes destination | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | delegated to `SavedRoutesView` row below |
| `EVFeatureSettings/Views/ProfileSheetView.swift` — Saved Places | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | ✅ in implementation; not directly previewable |
| `EVFeatureSettings/Views/ProfileSheetView.swift` — App Settings | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ |
| `EVFeatureLibrary/Views/SavedRoutesView.swift` | ✅ | ✅ | ✅ | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | ✅ (loaded + empty); loading/error not previewed |
| `EVFeatureLibrary/Views/SavedRouteRow.swift` | ✅ | ✅ | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | ✅ (planned+favorite vs. completed) |
| `EVDesignSystem/Components/EVPlaceRow.swift` | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | n/a (stateless) |
| `EVDesignSystem/Controls/EVMapControlMenu.swift` | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | ✅ in implementation; no dedicated preview |

Fixture infrastructure backing these previews (never invoked by real code,
preview-only, mirrors the deleted `PlanningCanvasPreviews.swift`/
`ActiveTripPreviews.swift` pattern):
- `EVFeaturePlanning/Previews/PlanningFixtures.swift`
- `EVFeatureTrip/Previews/TripFixtures.swift`
- `EVFeatureSettings/Previews/ProfileFixtures.swift`
- `EVFeatureLibrary/Previews/SavedRoutesFixtures.swift`

Remaining work for a later pass: run each preview on iPhone and iPad
canvases/simulators, capture DE and EN screenshots for the golden-path states,
add the missing component, pushed Profile-screen, loading/error, Dark, and
`.accessibility3` previews noted above. This matrix still has no macOS visual-check
column, so the regular-width `NavigationSplitView`/inspector presentation also
needs a separate macOS visual pass.

## Live on-device screenshot matrix (this pass)

**Updated 2026-08-10** for the target-mockup refactor. `01-ios-start.png`,
`02-ios-search.png`, and `04-ios-profile.png` were recaptured against the
current build and now show the profile button beside the search field (not
the earlier floating map control) and the horizontal quick-access chip row
(not the earlier vertical list). `03-ios-route-attempt-honest-error.png` from
the prior (2026-08-09) pass was removed rather than kept stale: this
environment's live MapKit place search returned no result for "Hamburg" within
the capture harness's timeout (no network egress in this sandboxed session, as
best as could be determined — not a regression from this pass's changes,
`SearchPlacesUseCase`/`MapKitDirectionsAdapter` were not touched), so a route
preview, a selected/priced station marker, and a many-stations/cluster view
could not be captured this round either. Capturing those three remains a real,
open gap for the next session with live network access, not something to
recreate from a stale screenshot.

Unlike the `#Preview`-canvas table above, the screenshots below are real
captures from a running `EVPlanner` build on the `iPhone 17 Pro` Simulator
(iOS 26.5) — not fixture-driven canvas previews. Captured via a temporary
XCUITest harness that was removed before this pass's commit (golden-path
functional coverage lives permanently in `EVPlannerUITests.swift`).

| File | State shown |
|---|---|
| `docs/ui/screenshots/01-ios-start.png` | Start: full-bleed map with the real current-location dot, search field with the profile button beside it in the same header row, horizontal quick-access chip row (Home/Work honest "isn't set up yet" state), "Recents" empty state. |
| `docs/ui/screenshots/02-ios-search.png` | Search field with "Hamburg" typed and the keyboard open; quick-access chips, empty Recents, and the empty "Saved and planned routes" state (this simulator run has no persisted `TripPlan`) still visible above the keyboard. |
| `docs/ui/screenshots/04-ios-profile.png` | Profile's sectioned index: Vehicles, Charging settings, Navigation, Saved routes, Places, App settings — unchanged by this pass, recaptured only for consistency with the other three. |

**Not captured this pass, and why:**
- **Route preview / planned route with charging stops** — place search never returned a result to select (see above).
- **Station selected / many stations in viewport (pin, labeled pill, cluster)** — same cause; no stations ever loaded into the visible viewport during this capture session, so `StationAnnotationBuilder`'s zoom-dependent rendering is unverified on-device this pass. It *is* covered by `StationAnnotationBuilderTests` (unit-level) and the new component `#Preview`s (canvas-level, light and dark).

**macOS screenshots were not captured this pass.** The macOS build was launched
and manually exercised via `xcodebuild ... -destination 'platform=macOS' build`
(succeeded) and Xcode's own live preview, but automated window capture
(`screencapture`/`osascript`) requires Screen Recording/Accessibility
permissions this environment cannot grant non-interactively, and
`scripts/verify.sh` itself already skips `EVPlannerUITests` execution on
`platform=macOS` for the same class of sandboxing reason (see that script's
own comment). The `NavigationSplitView`/`.inspector` regular-width layout is
therefore verified by a clean macOS build plus manual code review (ADR-0028),
not by a captured screenshot — a real gap, not an oversight, and the next
person with an interactive macOS session should close it.
