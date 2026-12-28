# Apple-Native Design and Quality Baseline

## Product character

The app should feel calm, precise and trustworthy rather than visually busy. It must use system conventions wherever they improve familiarity, while retaining a recognizable identity through typography hierarchy, spacing, iconography and a restrained accent treatment.

## Design principles

1. **Clarity before decoration** — the route, energy risk and next decision are always visually dominant.
2. **Progressive disclosure** — simple defaults first; advanced EV assumptions and station provenance remain available without crowding the primary workflow.
3. **Direct manipulation** — waypoints can be reordered and stations can be replaced from the map or itinerary.
4. **Explainability** — selected charging stops show concise reasons and uncertainty.
5. **Platform fluency** — each platform uses native navigation, toolbars, menus, sheets, inspectors, pointer interactions and keyboard commands.
6. **Continuity** — reopening a trip returns to a useful state, never a blank start screen.

## Required system behavior

- SwiftUI components and semantic system colors.
- Dynamic Type and scalable layouts.
- VoiceOver labels, values, hints and logical focus order.
- Reduce Motion, Increase Contrast and Differentiate Without Color support.
- Dark Mode from the first vertical slice.
- SF Symbols where semantically appropriate.
- Locale-aware distance, energy, time, decimal and currency formatting.
- Empty, loading, degraded, offline and error states designed explicitly.
- No blocking spinner for operations that can expose staged progress or cached results.

## Core screens

### Planning canvas
- search and destination entry
- vehicle and starting SoC summary
- map with route alternatives
- itinerary with driving and charging segments
- prominent plan action

### Route comparison
- total duration
- charging duration
- number of stops
- arrival reserve
- reliability score
- cost estimate when data supports it
- explanation of meaningful tradeoffs

### Charging stop detail
- station identity and operator/provider distinction
- compatible connectors and effective charging limit
- detour and estimated charge duration
- data freshness and confidence
- reason selected
- alternatives and avoid action

### Active trip
- next maneuver or route segment
- next charge stop and expected arrival SoC
- remaining distance/time
- persistent resume and replan controls

## Visual quality gates

Each user-facing slice requires:
- previews for iPhone, iPad and Mac where relevant
- light and dark appearance snapshots
- large Dynamic Type check
- German and English text expansion check
- empty/error/loading examples
- no hard-coded layout for a single screen size
- animation only when it communicates state or spatial continuity

## Design review responsibility

Sonnet implements approved designs using the shared design system. Codex reviews platform convention violations, accessibility regressions, state inconsistency, excessive custom controls and missing degraded states. Opus owns design-system boundaries, not individual pixel styling.
