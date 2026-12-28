# ADR-0027: Location Port for Current Origin

Status: Accepted

## Context

The map-first flow needs to initialize “start” from the device's current
coordinate and recenter the map on demand. Location access is an external Apple
framework concern, so neither feature code nor `EVDomain` may own Core Location
types or authorization machinery. The current pass does not implement continuous
navigation positioning: `NavigationProgress` remains the active-trip progress
model, and no port currently supplies a live position stream.

## Decision

Add the minimal `EVApplication.LocationPort` abstraction:

```swift
func currentCoordinate() async throws -> Coordinate
```

It is deliberately a one-shot read. `AppRootView` calls it during bootstrap and
when the user taps the recenter control, and uses the returned `EVCore.Coordinate`
as the current planning origin when none is selected. Authorization, restriction,
unavailability, and transport failures are represented by `LocationError`;
standard task cancellation continues to propagate as `CancellationError`.

`EVMapKitAdapters.CoreLocationAdapter` implements the port. Its production source
iterates `CLLocationUpdate.liveUpdates()`, returns the first valid, non-negative-
accuracy location, and then ends the call. The async-sequence API is available
from iOS 17/macOS 14 and is therefore inside ADR-0025's iOS/macOS 26 floor. It
avoids introducing the older `CLLocationManagerDelegate` plus continuation and
manual authorization-state bridge solely to satisfy a single async request;
`CLLocationUpdate` carries authorization-denied/restricted state directly.

A continuously updating map position dot or navigation location stream is
explicitly out of scope for this pass. Adding one requires a separate lifetime,
energy, authorization, background-execution, and active-trip ownership decision;
it must not be inferred from this one-shot port.

## Consequences

- Feature and composition code depend on an injectable `LocationPort` and
  `EVCore.Coordinate`, not Core Location.
- Location acquisition is deterministic to fake in tests and has no delegate
  lifetime tied to a SwiftUI view.
- The apparent current-location marker is a snapshot and does not move until a
  later read. This is intentional, not a claim of live tracking.
- `EVMapKitAdapters` remains the only module that imports CoreLocation, matching
  the machine-enforced dependency table.

## Alternatives considered

- **Expose `AsyncSequence<Coordinate>` now.** Rejected: no current consumer needs
  continuous updates, and its lifetime/background semantics have not been
  designed.
- **Use `CLLocationManagerDelegate` behind the same port.** Rejected: the modern
  async sequence already provides the required authorization and location events
  without a delegate/continuation bridge.
- **Call Core Location directly from `AppRootView` or a feature model.** Rejected:
  it would bypass the application port boundary and make the dependency harder to
  substitute in tests.
