# ADR-0003: Minimum OS Versions, Swift 6 Language Mode, visionOS Removed

Status: Accepted

## Context

The Xcode project as generated targets iOS/macOS/xrOS 26.5 with
`SWIFT_VERSION = 5.0`. `CLAUDE.md` requires "Swift Concurrency with strict
concurrency checking," which Swift 5 mode does not enforce by default. No product
document mentions visionOS; `xros`/`xrsimulator` in `SUPPORTED_PLATFORMS` and
device family `7` are template artifacts, not a deliberate scope decision. A very
high minimum OS (26.5, effectively the newest release) would exclude nearly the
entire installed base and block real-world testing before the app has any users, and
constant `@available` gating for OS 26-only APIs was never requested.

## Decision

- Minimum OS: **iOS/iPadOS 18, macOS 15.**
- `SUPPORTED_PLATFORMS`: `iphoneos iphonesimulator macosx`. `TARGETED_DEVICE_FAMILY`:
  `1,2` (iPhone, iPad).
- `SWIFT_VERSION`: **6.0** (Swift 6 language mode, strict concurrency enforced at
  compile time).
- Apple Foundation Models and other OS-26-only APIs are consumed later behind
  `@available` checks in the dedicated `EVIntelligence` module (ADR-0016), never as
  a project-wide minimum-OS requirement.

## Consequences

- Positive: strict concurrency violations are compile errors from Slice 0 onward,
  matching `CLAUDE.md` exactly, rather than being retrofitted after data races have
  already been written.
- Positive: iOS 18 / macOS 15 covers SwiftData in its stable, well-documented
  generation and MapKit's traffic-aware directions API, both required by
  `docs/engineering/ENGINEERING_BRIEF.md`, without needing the newest OS release.
- Positive: removing visionOS removes a third test destination and a set of
  spatial-design decisions (`apple-skills:visionos` scope) that no product document
  asked for, at zero cost to revisit — re-adding `xros` to `SUPPORTED_PLATFORMS`
  later is a build-setting change, not an architecture change, because no module
  boundary in `docs/Architecture/01-MODULES.md` was drawn around visionOS.
- Negative: some very recent SwiftUI/SwiftData APIs are unavailable without
  `@available` gating; expected to be rare in practice, and Slice 0's build
  succeeding on this baseline is the concrete verification.

## Alternatives considered

- **iOS/iPadOS 26, macOS 26 (keep current template settings).** Rejected: newest
  APIs without availability checks, but device coverage is minimal at this point in
  the OS release cycle, and it works against real-world testing before a paid
  Developer Program membership even exists for wider distribution.
- **iOS/iPadOS 17, macOS 14.** Considered for maximum reach. Rejected in favor of
  18/15: avoids SwiftData's first-generation migration/CloudKit rough edges
  (documented Apple-side limitations in the 17-era SwiftData/CloudKit integration)
  and reduces `@available` branching in the design system, at an acceptable
  reduction in device coverage for a pre-launch app.
- **Keep visionOS in scope.** Rejected: zero product-document basis, and keeping it
  would force premature immersive-space/ornament decisions the product spec never
  asked for.
