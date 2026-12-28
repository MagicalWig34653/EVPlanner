# ADR-0015: CarPlay as an iOS-Only Module, Entitlement-Gated

Status: Proposed — becomes Accepted when the CarPlay entitlement is requested and
the slice begins, per `docs/engineering/ROADMAP_SEED.md` Phase 6.

## Context

`docs/engineering/PLATFORM_STRATEGY.md`: "No domain model may import CarPlay. The
future CarPlay target observes the same `ActiveTripSession` and invokes application
use cases. Removing the CarPlay target must not affect iPhone, iPad, macOS, domain
tests or planner behavior." `CLAUDE.md`: "CarPlay code must remain in an optional
adapter/target and must not be required for core builds." CarPlay entitlement
requires Apple approval and is deferred until the core app is functional
(`docs/product/PRODUCT_SPEC.md`: "CarPlay: deferred thin presentation adapter after
entitlement approval"). Technically, however, a CarPlay navigation app's scene
delegate (`CPTemplateApplicationSceneDelegate`) must be registered by the iOS app
target itself — Apple's CarPlay integration model does not support routing scene
lifecycle events to a genuinely separate app target the way, for example, a widget
extension can be separate.

## Decision (proposed)

CarPlay's business logic and template-building code lives in `EVCarPlay`, an SPM
library target scoped `.when(platforms: [.iOS])` (per ADR-0002's single-app-target
model), depending only on `EVApplication` (never `EVDomain`/`EVCore` directly,
never any adapter module). The `EVPlanner` app target contains only the minimal
CarPlay scene *registration* (`CPTemplateApplicationSceneDelegate` conformance,
wrapped in `#if canImport(CarPlay)`), which immediately delegates to `EVCarPlay`.
"No separate app target" (technically required by Apple's CarPlay model) is
reconciled with `PLATFORM_STRATEGY.md`'s isolation intent by drawing the isolation
boundary at the **module** level instead: everything except scene registration is
in `EVCarPlay`, and `EVCarPlay` is not referenced by any other module — so removing
it (deleting its target declaration and the `#if canImport(CarPlay)` block) is the
entire removal, with zero impact on iPhone/iPad/macOS/domain code, satisfying the
stated requirement in substance even though a literal separate *app* target isn't
what Apple's CarPlay model allows.

## Consequences (anticipated)

- Positive: `EVDomain`/`EVApplication`/`EVCore` never reference CarPlay in any form,
  satisfying "No domain model may import CarPlay" literally, not just in spirit.
- Positive: `EVCarPlay` reads `ActiveTripSession` and invokes existing use cases
  exactly as iPhone/iPad/macOS feature modules do — CarPlay is architecturally "one
  more observer of the same session," not a parallel navigation implementation.
- Positive: because `EVCarPlay` is depended on by nothing else, deleting it is a
  two-line change (target declaration, scene registration block) with no ripple
  effect — verified as an explicit check when the slice is built.
- Negative — stated explicitly since it's a deviation from the literal wording of
  `PLATFORM_STRATEGY.md`: the small scene-registration shim *does* live in the
  `EVPlanner` app target, not in a separate target, because Apple's CarPlay
  integration model requires it there. This ADR records that this is a hard Apple
  platform constraint, not an architectural choice, and that the isolation
  guarantee is preserved at the module boundary instead.

## Alternatives considered

- **A genuinely separate CarPlay app target.** Not viable: Apple's CarPlay scene
  lifecycle is tied to the app target that owns `Info.plist`'s CarPlay scene
  configuration; a second app target would mean a second app, not a CarPlay
  adapter for this one. Ruled out as technically infeasible for this product's
  actual goal (CarPlay as a thin presentation layer over the *same* app and trip
  session).
- **Put CarPlay logic directly in the `EVPlanner` app target with no separate
  module.** Rejected: would make "removing CarPlay" require picking through
  scattered `#if canImport(CarPlay)` blocks across the app target instead of
  deleting one self-contained module, and would make it easy for CarPlay-specific
  code to accidentally reference feature-module SwiftUI types not meant for it.
