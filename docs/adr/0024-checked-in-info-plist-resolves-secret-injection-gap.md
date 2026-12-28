# ADR-0024: Checked-In Info.plist Resolves Secret-Injection Gap

Status: Accepted · Resolves ADR-0021's runtime Info.plist injection gap

## Context

ADR-0021 and `docs/Architecture/06-API-CONTRACT.md` recorded that the
xcconfig-sourced GoingElectric build setting resolved correctly, but
`GENERATE_INFOPLIST_FILE = YES` only materialized Apple's recognized Info.plist
keys. Xcode silently omitted the custom `GoingElectricAPIKey` key, so
`Bundle.main.infoDictionary` could not supply it to `InfoPlistSecretProvider`.
That gap explicitly blocked the first slice wiring `GoingElectricClient` behind a
real screen.

Slice 6 is that slice. Before changing the build configuration, the exact
Info.plist key sets produced by real Debug builds were captured for both app
destinations. The replacement must preserve those platform-specific keys rather
than reconstructing them from assumptions.

Placing an Info.plist inside the file-system-synchronized `EVPlanner/` folder has
an additional Xcode constraint: without an explicit membership exception, Xcode
also treats the file as an automatically discovered resource. Resource copying
then collides with the app target's normal `INFOPLIST_FILE` processing because
both commands write the same output path.

## Decision

The app target's Debug and Release configurations use the checked-in
`EVPlanner/Info.plist`, set `GENERATE_INFOPLIST_FILE = NO`, and set
`INFOPLIST_FILE = EVPlanner/Info.plist`.

The checked-in file reproduces the exact key sets captured from the real iOS and
macOS Debug build products before this change, using the appropriate Xcode build-
setting placeholders, and adds `GoingElectricAPIKey = $(GOINGELECTRIC_API_KEY)`.
The target's synchronized-folder configuration uses a
`PBXFileSystemSynchronizedBuildFileExceptionSet` to exclude `Info.plist` from
automatic resource membership while retaining normal Info.plist processing.

This does not alter ADR-0021's security conclusion. A key shipped in an app bundle
is extractable through static analysis. This is a configuration mechanism, not
access control, and documentation, code comments, and UI copy must never imply
otherwise.

## Consequences

- The custom bundle key now reaches `Bundle.main.infoDictionary`, closing the
  runtime injection gap that ADR-0021 identified.
- Debug and Release share an explicit, reviewable Info.plist whose platform key
  set matches the previously synthesized build products.
- The synchronized-folder exception is required to prevent duplicate Info.plist
  production commands; moving or renaming the file requires updating both
  `INFOPLIST_FILE` and that membership exception.
- The real value remains sourced from the git-ignored `Config/Secrets.xcconfig`.
  Keeping it out of the repository reduces accidental repository disclosure but
  does not prevent extraction from a distributed app.

## Alternatives considered

- **Continue generated Info.plist synthesis.** Rejected because it silently omits
  the custom key required by `InfoPlistSecretProvider`.
- **Generate a Swift constant in a build phase.** Rejected because the checked-in
  Info.plist closes the gap using Xcode's standard bundle-configuration path and
  keeps the resulting key set directly reviewable.
- **Add the checked-in Info.plist without a synchronized-folder exception.**
  Rejected because Xcode then attempts to copy it as a resource in addition to
  processing it as `INFOPLIST_FILE`, producing colliding output commands.
