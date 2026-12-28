# ADR-0028: Native Sidebar and Inspector Map Shell

Status: Accepted · Supersedes the macOS/iPad-regular layout decision in ADR-0026

## Context

ADR-0026 established the map-first application shell and removed the root tab
bar. Its regular-width implementation placed the same sheet content in a fixed
380-point leading Glass column. That treated start/search content and
contextual route, station, or navigation content as one interchangeable panel,
and it recreated window-management behavior that SwiftUI already provides on
iPad and macOS.

The current composition has three distinct responsibilities: persistent browse
and search content, the map, and contextual detail. Compact iPhone layouts still
need to serialize those responsibilities into the existing bottom sheet because
there is not enough width to display both panels.

## Decision

`EVDesignSystem/Shell/EVMapSheetShell.swift` is a generic three-slot shell:
`sidebar`, `map`, and `inspector`, plus an `isInspectorPresented: Binding<Bool>`.
It remains domain-agnostic.

On regular-width iPad layouts and on macOS, the shell uses
`NavigationSplitView { sidebar } detail: { map }`. The detail view presents the
contextual slot with `.inspector(isPresented:)`, while the sidebar uses
`.navigationSplitViewColumnWidth(min: 280, ideal: 340, max: 420)`. This replaces
ADR-0026's fixed 380-point leading Glass column.

On compact-width iPhone layouts, the persistent, non-dismissible bottom sheet
and its detents are unchanged. The sheet shows `inspector` while
`isInspectorPresented` is true and `sidebar` otherwise.

`EVAppComposition.AppRootView` decides whether the inspector is presented from
`MapShellModel.Stage` and `ActiveTripModel.state`; the design-system shell does
not interpret either feature state.

ADR-0026's map-first and **no tab bar** decisions remain fully in force. This
ADR supersedes only ADR-0026's macOS/iPad-regular layout description.

## Consequences

- Regular-width layouts gain native sidebar resizing, window adaptation, and a
  trailing contextual inspector instead of a hardcoded leading panel.
- Browse/search content can remain visible while route preview/edit, station
  detail, or active-navigation content appears independently.
- Compact iPhone behavior remains familiar and space-efficient, but only one of
  sidebar or inspector content is visible in the bottom sheet at a time.
- `AppRootView` carries the cross-feature presentation policy; the generic shell
  retains no route, station, or trip knowledge.

## Alternatives considered

- **Keep the fixed 380-point Glass column.** Rejected: it conflates persistent
  navigation with contextual detail and does not participate in native split-view
  sizing behavior.
- **Show sidebar and inspector simultaneously on compact iPhone.** Rejected:
  the available width cannot support two useful map-adjacent panels; the existing
  persistent bottom sheet already provides the appropriate compact interaction.
- **Use a bottom sheet on every platform.** Rejected for the same reason as in
  ADR-0026: it underuses regular-width iPad and macOS space and obscures the map.
