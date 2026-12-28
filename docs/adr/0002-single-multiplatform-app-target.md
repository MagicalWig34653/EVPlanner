# ADR-0002: Single Multiplatform App Target

Status: Accepted

## Context

`docs/engineering/PLATFORM_STRATEGY.md` explicitly asks the architect to "compare a
single multiplatform app target against separate iOS and macOS targets" and to
"prefer shared feature code, not a lowest-common-denominator user interface." The
app must feel native on iPhone, iPad, and macOS (`docs/product/DESIGN_QUALITY.md`)
while sharing all domain/application logic (`CLAUDE.md`).

## Decision

One Xcode app target (`EVPlanner`), building for `iphoneos`, `iphonesimulator`, and
`macosx`. Platform differentiation happens inside feature modules — each exports a
platform-specific scene/view composition consuming the same `EVApplication` view
models — not by branching in the domain or application layers, and not by
maintaining two app targets with duplicated Info.plist/entitlement/build-setting
configuration.

## Consequences

- Positive: one scheme, one set of build settings, one place to configure
  entitlements as they're added later (CloudKit, background modes). Less
  configuration drift between platforms than two targets would have.
- Positive: a shared `ActiveTripSession` and shared use cases are the *only* option
  when there's one target with one composition root — this ADR and ADR-0001
  reinforce each other structurally.
- Negative: any platform-specific Info.plist key or entitlement that must differ
  between iOS and macOS builds requires target-membership or build-setting
  conditionals within the single target rather than a naturally separate file.
  Accepted: Xcode's per-platform build settings (`$(PLATFORM_NAME)`-conditioned
  settings) handle the cases expected at this app's scope (background modes,
  CloudKit container identifiers where they eventually differ).
- Negative: a future feature that is *only* meaningful on one platform (e.g. a
  macOS-only command-palette power feature) still lives in a module built for all
  platforms unless explicitly wrapped in `#if os(macOS)` or platform-conditioned
  target membership at the SPM level (`.when(platforms: [.macOS])`). Acceptable —
  same technique already planned for `EVCarPlay` (iOS-only module) in ADR-0015.

## Alternatives considered

- **Separate `EVPlannerIOS` and `EVPlannerMac` app targets over the same SPM
  modules.** Considered seriously because it gives maximum freedom over
  entitlements, Info.plist, and per-platform resources. Rejected because the app's
  UI differentiation need (sidebar/inspector on Mac vs. NavigationStack on iPhone)
  is already achievable through SwiftUI scene composition without a second app
  target, and two targets double the CI/scheme surface for a benefit not currently
  needed. Revisiting this ADR is cheap if a genuine per-target need (e.g.
  drastically different capabilities requiring separate provisioning profiles)
  emerges later — the SPM module boundaries underneath are unaffected either way.
