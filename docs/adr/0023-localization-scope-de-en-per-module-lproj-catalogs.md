# ADR-0023: Localization Scope DE/EN via Per-Module lproj Catalogs

Status: Accepted

## Context

`08-IMPLEMENTATION-SLICES.md` listed localization scope beyond German and English
as an open decision blocking Slice 5. Before this slice the repository had no
localization resources or package localization configuration. Slice 5 needed a
format that works both in Xcode and in the SwiftPM command-line build and test path
that `scripts/verify.sh` actually invokes.

String Catalogs (`.xcstrings`) were evaluated with a minimal SwiftPM reproduction
during Slice 5. In this project's toolchain, `swift build` and `swift test` only
raw-copied the `.xcstrings` resource instead of compiling it; localized lookups
silently failed. The same reproduction showed that traditional
`.lproj/Localizable.strings` resources are processed correctly by both SwiftPM's
command-line tools and `xcodebuild`.

The reproduction also found `String(localized:bundle:locale:)`'s explicit
`locale:` parameter unreliable for forcing a bundle language other than the
system-preferred language in this toolchain. Tests and production behavior must not
claim that parameter provides a dependable runtime language override.

## Decision

Support German (`de`) and English (`en`) for now. English is the Swift package's
`defaultLocalization`. Whether the product expands beyond DE/EN remains explicitly
open for a later slice; this ADR does not decide the eventual language set.

Each UI module owns its strings alongside its code. `EVDesignSystem` and
`EVFeaturePlanning` each use
`Resources/{en,de}.lproj/Localizable.strings`, so a module's localized strings ship
with that module rather than living in one app-wide catalog. Future UI modules
follow the same ownership pattern when they acquire localized UI.

Production lookups use `Bundle.module` and rely on its natural resolution against
the system's preferred languages. Production code never passes an explicit locale
override to `String(localized:bundle:locale:)`.

## Consequences / Tradeoffs

- DE/EN resources compile and resolve through both `swift build`/`swift test` and
  `xcodebuild`, matching the repository's real verification paths.
- Module ownership keeps reusable component strings with `EVDesignSystem` and
  planning strings with `EVFeaturePlanning`; keys and translations do not depend on
  an app target being present.
- `.xcstrings` features are unavailable under the current toolchain because String
  Catalogs were rejected on observed behavior, not preference. The decision can be
  revisited if SwiftPM command-line builds demonstrably compile them correctly.
- There is no production in-app language override. Language follows normal bundle
  and system-preference resolution.
- Supporting languages beyond DE/EN, and richer plural rules needed by those
  languages, remain later decisions.
