# ADR-0030: Zoom-Dependent Station Annotations

Status: Accepted

## Context

The map-first shell can receive more charging stations than can be rendered as
full labels without obscuring the map or creating excessive annotation overdraw.
The newest iPhone target mockup also establishes a progressive visual hierarchy:
distant stations are summarized, medium-distance stations remain recognizable as
pins, and nearby stations expose provider and price information.

SwiftUI's `Map` and `Annotation` APIs do not expose a clustering identifier.
`clusteringIdentifier` exists only on UIKit's `MKMarkerAnnotationView`, so using
system clustering would require replacing the existing SwiftUI map composition
with an annotation-view bridge.

## Decision

`EVFeaturePlanning/Models/StationAnnotationBuilder.swift` implements deterministic
grid clustering from scratch. The builder is a pure namespace whose inputs are
stations, viewport span and center, category projection, and price projection.
It does not import SwiftUI or depend on `PlanningMapLayer`; MapKit appears only in
the viewport value types. This keeps zoom, cap, ordering, and representative
selection independently unit-testable instead of embedding them in view-building
code.

The viewport span's approximate geographic diagonal selects three detail levels:

- At or above 20 km, stations are grouped into a 12-by-12 viewport-scaled
  latitude/longitude grid and rendered as `EVMapClusterBadge` annotations.
  Selecting a cluster recenters the camera on its averaged coordinate and reduces
  the current span to one third.
- From 3 km up to, but not including, 20 km, stations render as the existing
  icon-and-shape `ChargingStationMarker` without a text label.
- Below 3 km, up to 40 stations render as `EVMapMarkerPill` annotations with
  provider name and a resolved price or an explicit unavailable-price value.

At individual-station zoom levels, no more than 150 stations receive a full pin
or pill. Stations beyond that cap remain present and tappable as a quieter
shape-only `.dot`; this is a rendering fallback, not data filtering. At close
zoom, stations beyond the separate 40-label cap remain full icon pins until the
150-station cap is reached.

Cluster representatives use a total ordering: category priority (planned stop,
then preferred provider, then standard), highest connector power, and finally
the content-derived `ChargingSiteID`. Cluster output and the individual cap
ordering are also deterministic. The implementation never relies on a
position-dependent `Array.max(by:)` tie; duplicate `UserPreferencesRecord`
reconciliation established the same ordering precedent.

## Consequences

- Dense and distant views retain station coverage without drawing every station
  at maximum visual weight.
- Category is never color-only: cluster badges carry the representative's
  symbol, while labeled pills carry both symbol and category-specific shape.
- The thresholds and caps are named constants and covered by nine focused tests
  in `StationAnnotationBuilderTests.swift`, independent of SwiftUI rendering.
- Grid clusters approximate screen-space grouping; their boundaries can change
  when the viewport changes, and they are not UIKit `MKClusterAnnotation`
  instances.
- `PlanningMapLayer` remains responsible for mapping feature categories to
  design-system marker styles and for performing the camera change on selection.

## Alternatives considered

- **Bridge to `MKMapView` and `MKMarkerAnnotationView`.** Rejected: it would
  replace the existing SwiftUI `Map` composition solely to obtain
  `clusteringIdentifier`, adding delegate and state synchronization complexity.
- **Render every station as a labeled pill.** Rejected: labels overlap at medium
  and wide zoom and make station count directly determine rendering cost.
- **Put clustering inline in `PlanningMapLayer`.** Rejected: viewport policy,
  cap behavior, and deterministic ordering would be coupled to SwiftUI view code
  and substantially harder to test in isolation.
- **Drop stations after a fixed count.** Rejected: a quieter `.dot` preserves
  honest viewport coverage and selection without full annotation overdraw.
