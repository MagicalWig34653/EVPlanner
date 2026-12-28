# ADR-0025: Minimum OS Raised to iOS/iPadOS 26 and macOS 26

Status: Accepted · Supersedes the OS-minimum decision in ADR-0003

## Context

`docs/ui/UI_VISION.md` specifies a map-first shell built on Liquid Glass
(`.glassEffect`, `GlassEffectContainer`, adaptive bottom sheets with
`presentationBackgroundInteraction`) and explicitly targets "iOS 26+". ADR-0003
had pinned the minimum OS to iOS/iPadOS 18 and macOS 15 for device-coverage
reasons that predate the UI vision. Building the vision's glass surfaces behind
`@available(iOS 26, *)` gates on an 18-minimum project would require two
parallel styling paths (Material fallback vs. Glass) for every shell surface,
doubling the preview matrix and the accessibility-review surface for a
pre-launch app with no installed base yet to protect. Only an iOS 26.5
simulator runtime is available in this environment.

## Decision

Raise the minimum OS to **iOS/iPadOS 26, macOS 26**. `IPHONEOS_DEPLOYMENT_TARGET`
and `MACOSX_DEPLOYMENT_TARGET` in `EVPlanner.xcodeproj/project.pbxproj`, and
`platforms` in `Packages/EVPlannerKit/Package.swift`, are updated accordingly.
Swift 6 language mode and `TARGETED_DEVICE_FAMILY = "1,2"` (iPhone, iPad) are
unaffected. `SWIFT_VERSION` stays 6.0.

Liquid Glass APIs are used directly in `EVDesignSystem` shell/surface
components without `@available` gating — the minimum OS guarantees
availability. `EVDesignSystem` still degrades within iOS 26 for
`accessibilityReduceTransparency`, which is an accessibility setting, not an
OS-version gate.

## Consequences

- Positive: one styling path per shell surface instead of two; the UI vision's
  Glass/Material principle is implementable without conditional compilation
  noise across the design system.
- Positive: iOS 26's `Map` and `presentationDetents`/
  `presentationBackgroundInteraction` APIs are used at their current, most
  capable revision.
- Negative: device coverage narrows to iOS/iPadOS 26 and macOS 26 hardware.
  Accepted explicitly by the project owner given the app has no installed
  base yet — re-lowering later is a build-setting change, not an architecture
  change, exactly as ADR-0003 already argued for its own reversibility.
- ADR-0003's Swift-version and visionOS-removal decisions are unchanged and
  remain in force; only its OS-minimum decision is superseded by this ADR.

## Alternatives considered

- **Keep iOS 18/macOS 15, gate Glass behind `@available`.** Rejected: doubles
  every shell component's styling path and preview matrix for a project with
  no shipped users to protect from the coverage loss.
- **iOS 18 with Material only, no Glass.** Rejected: contradicts
  `docs/ui/UI_VISION.md`'s explicit "iOS 26+" target and its Glass/Material
  design principle.
