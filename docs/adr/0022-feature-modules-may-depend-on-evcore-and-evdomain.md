# ADR-0022: Feature Modules May Depend on EVCore and EVDomain

Status: Accepted

## Context

Feature modules were originally restricted to `EVApplication` and
`EVDesignSystem`. Slice 5's planning canvas exposed the practical problem with that
rule: `PreviewRouteEnergyUseCase` already returns `EVDomain` values such as
`RouteCandidate` and `ReachabilityEnvelope`, which in turn contain `EVCore`
primitives such as `Distance` and `StateOfCharge`. The feature must render those
values, along with domain values such as `ChargingStation` on later screens.

The boundary that protects domain purity is the direction of the dependency:
presentation may consume domain values, while `EVDomain` must never depend on a
feature module. Preventing the UI-to-domain dependency did not strengthen that
boundary.

## Decision

`EVFeaturePlanning`, `EVFeatureTrip`, `EVFeatureLibrary`, and
`EVFeatureSettings` may import `EVCore` and `EVDomain` in addition to
`EVApplication` and `EVDesignSystem`. Feature modules still cannot import concrete
adapter modules or persistence directly; those dependencies remain injected behind
`EVApplication` ports and use cases.

`EVDesignSystem` is unaffected. It may accept `EVCore` unit values for formatting,
but it must never import `EVDomain`. Turning a `RouteCandidate`, `ChargingStation`,
or other domain value into screen-specific view data remains the feature module's
responsibility.

The rule is recorded in `docs/Architecture/01-MODULES.md` and
`docs/Architecture/02-DEPENDENCY-RULES.md`, and is enforced for production target
dependencies by `scripts/check-imports.sh`'s `allowed_target_deps_for()` table.

## Consequences / Tradeoffs

- Feature views and models can consume use-case results directly without a second,
  structurally identical model layer.
- Domain purity is unchanged: `EVDomain` still cannot import SwiftUI or any feature
  module, and feature modules still cannot reach adapters directly.
- Feature modules are coupled to the public domain values they display. A
  screen-specific projection is still appropriate when it adds presentation state
  or combines values, as Slice 5's `RouteEnergyPreviewRow` does; it is not required
  merely to rename every domain field.
- The rejected alternative was to mirror every consumed domain shape as an
  `EVApplication` presentation DTO. That would double the model and mapping work
  without a safety benefit, because UI → domain was never the dependency direction
  the architecture needed to prevent; domain → UI remains impossible.
