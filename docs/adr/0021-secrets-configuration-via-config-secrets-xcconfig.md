# ADR-0021: Secrets Configuration via Config/Secrets.xcconfig

Status: Accepted · Supersedes ADR-0019 §2's file name only · Runtime Info.plist
injection gap resolved by ADR-0024

## Context

ADR-0019 named `Config/GoingElectric.xcconfig` and a provider-specific example.
Slice 4 needs one configuration convention that can hold future credentials without
adding one file convention per provider. The repository must document required
settings without committing their real values.

This decision cannot make an on-device credential secret from the device owner. A
key shipped inside an app bundle or compiled binary is extractable through static
analysis.

## Decision

Rename the local, git-ignored file to `Config/Secrets.xcconfig` and check in
`Config/Secrets.template.xcconfig`. Remove the former
`Config/GoingElectric.xcconfig.example`. The app target uses the local secrets file
as its Debug and Release `baseConfigurationReference`; adapters receive values only
through `SecretProviding` and do not read build configuration directly.

This mechanism is configuration, not access control. Documentation, code comments,
and UI copy must never imply that xcconfig injection prevents extraction from a
distributed app. Rotation and provider-side controls remain the available response
to key disclosure.

## Consequences

ADR-0024 resolves the runtime Info.plist injection gap described below by adopting
a checked-in app Info.plist; the original Slice 4 consequences remain as the
historical context for that follow-up decision.

- One provider-neutral file convention accommodates future credentials while the
  template and `.gitignore` make repository hygiene explicit.
- The GoingElectric key resolves as an Xcode build setting, but runtime injection is
  **not yet complete**. With `GENERATE_INFOPLIST_FILE = YES`, the Xcode version used
  for Slice 4 synthesizes Apple's recognized keys but does not materialize the
  custom `GoingElectricAPIKey`; `Bundle.main.infoDictionary` therefore cannot
  supply it to `InfoPlistSecretProvider`.
- Resolving that gap requires a chosen mechanism, such as a checked-in Info.plist
  replacing synthesis or a build phase that generates a Swift constant. Slice 4
  chooses neither because no feature constructs `GoingElectricClient` in a running
  app. The gap blocks the first slice that wires the client behind a real screen,
  not Slice 4's library implementation or deterministic tests.
- Keeping the real xcconfig out of git prevents accidental repository disclosure;
  it does not prevent extraction from a built app.

## Alternatives considered

- **Keep `GoingElectric.xcconfig`.** Rejected because the file convention is
  unnecessarily provider-specific and would multiply as integrations are added.
- **Describe bundle embedding as secret protection.** Rejected as false: a compiled
  client must be able to recover the value, so a capable analyst can recover it too.
- **Resolve Info.plist synthesis during Slice 4.** Deferred because both viable
  mechanisms change app-target build composition and no Slice 4 screen consumes the
  client; the choice belongs at the first real composition call site.
