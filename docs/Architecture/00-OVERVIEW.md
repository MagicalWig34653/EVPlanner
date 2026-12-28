# Architecture Overview

Status: Accepted · Owner: Architecture (Opus)

This document is the entry point into `docs/Architecture/`. It describes the layered
module structure, why it exists, and how the three target platforms (iPhone, iPad,
macOS) share it. Read this first, then follow the numbered documents for detail on a
specific concern. ADRs in `docs/adr/` record the decisions behind each choice made
here; this document states the resulting shape, ADRs state the reasoning.

## Why a layered module structure

`CLAUDE.md` requires that "domain and application logic" be shared across iPhone,
iPad, and macOS while allowing platform-specific presentation, and that the "domain
layer must not import SwiftUI, UIKit, CarPlay, MapKit UI types, or provider SDKs."
A single app target with folders cannot enforce that boundary — nothing stops a
domain file from `import MapKit` by accident, and the mistake is invisible until a
much later refactor. Swift Package Manager targets enforce it structurally: a target
can only see the public API of the packages it declares as dependencies. Compiling is
the enforcement mechanism, not code review discipline.

## Module graph

```
EVPlanner (App target: @main, WindowGroup/DocumentGroup wiring, Info.plist, entitlements)
  │
  └── EVAppComposition            Composition root — the only module that imports
      │                           every adapter and every feature module.
      │
      ├── EVFeaturePlanning       ┐
      ├── EVFeatureTrip           │  SwiftUI feature modules.
      ├── EVFeatureLibrary        │  Each depends on EVApplication + EVDesignSystem,
      ├── EVFeatureSettings       ┘  never on an adapter or on EVPersistence directly.
      │     │
      │     ├── EVDesignSystem    Tokens, formatters, shared components, a11y ids.
      │     └── EVApplication ────────────────┐
      │                                        │
      ├── EVPersistence           SwiftData records, mappers, repositories.
      ├── EVMapKitAdapters        Directions, local search, geocoding.
      ├── EVChargingAPIClient     URLSession client, direct to GoingElectric.
      │     (each of the three above implements one or more EVApplication ports)
      │                                        │
      └── EVApplication ◄──────────────────────┘
            Use cases, ports (protocols), ActiveTripSession actor.
            │
            └── EVDomain
                  Value types + pure domain services (energy, planning, pricing,
                  optimizer, state machines). No side effects, no I/O.
                  │
                  └── EVCore
                        Units, geo primitives, typed ids, Clock protocol.
                        Foundation only.
```

Arrows point from dependent to dependency (top depends on bottom). The full allowed/
forbidden import matrix is in `02-DEPENDENCY-RULES.md`.

Everything lives in one local Swift package, `Packages/EVPlannerKit`, declared with
multiple library targets in one `Package.swift`. This is one build graph with no
cross-package versioning to manage — see ADR-0001 for the alternative considered
(one package per layer) and why it was rejected for this project's size.

## Future extension points (not built yet)

Two modules are designed for but not created until their own slice:

- **`EVCarPlay`** — `.iOS`-only target, depends only on `EVApplication`. See
  ADR-0015 for why CarPlay code cannot live in a fully separate *app* target even
  though it lives in a separate *module*.
- **`EVIntelligence`** — Apple Foundation Models integration, `@available`-gated,
  depends only on `EVApplication`. See ADR-0016.

Neither is referenced by any module built in Phase 1–15. Adding them later changes
`EVAppComposition` and the app target's scene registration only.

## Platform differentiation without a lowest-common-denominator UI

One app target, per ADR-0002. Platform differences are handled by feature modules
exporting platform-specific scene/view compositions that consume the *same*
`EVApplication` view models and use cases — never by branching the domain layer:

- **iPhone** — `NavigationStack`, sheets, compact itinerary cards, full-screen map.
- **iPad** — `NavigationSplitView` (library | map | itinerary), multitasking-aware
  layout, detailed station comparison panes.
- **macOS** — sidebar (vehicles, trips, favorites) + map workspace + itinerary table
  + inspector, `CommandMenu`, keyboard shortcuts, drag-and-drop waypoint reordering,
  multiple windows via `WindowGroup(for: TripPlanID.self)`.

Each feature module contains `#if os(...)` branching only at the composition level
(which scene/layout to assemble), never inside domain-facing view models.

## What lives where — one-line summary

| Layer | Contains | Detail |
|---|---|---|
| `EVCore` | Units, geo primitives, ids | `01-MODULES.md` |
| `EVDomain` | Value types, pure services | `03-DOMAIN-MODEL.md`, `05-PLANNING-PIPELINE.md` |
| `EVApplication` | Use cases, ports, `ActiveTripSession` | `03-DOMAIN-MODEL.md` |
| `EVPersistence` | SwiftData stores, migration | `04-PERSISTENCE-AND-SYNC.md` |
| `EVMapKitAdapters` | MapKit-backed port implementations | `05-PLANNING-PIPELINE.md` |
| `EVChargingAPIClient` | Direct GoingElectric client (ADR-0019) | `06-API-CONTRACT.md` |
| Feature modules + `EVDesignSystem` | SwiftUI | `docs/product/DESIGN_QUALITY.md` |
| `EVAppComposition` | Wiring | this document |

## Verification and testing

`07-TESTING-STRATEGY.md` maps every layer to a test type. `08-IMPLEMENTATION-SLICES.md`
sequences the build so that the lowest, most-reused layer (`EVCore`/`EVDomain`
energy math) is built and proven first.
