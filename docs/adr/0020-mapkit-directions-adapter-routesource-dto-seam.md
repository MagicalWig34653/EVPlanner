# ADR-0020: MapKit Directions Adapter RouteSource DTO Seam

Status: Accepted

## Context

`DirectionsPort` must be testable without live MapKit calls and must not leak
framework types into `EVApplication` or `EVDomain`. SDK inspection during Slice 4
confirmed that `MKDirections.Response`, `MKRoute`, and `MKRoute.Step` have no usable
public construction or serialization surface for fixtures; their relevant
properties are read-only. They are also unsuitable values to move through the
adapter's Swift 6 concurrency boundary.

Task cancellation does not automatically invoke `MKDirections.cancel()`. The
adapter therefore needs an explicit bridge between structured-concurrency
cancellation and MapKit cancellation.

## Decision

Introduce an internal `RouteSource` protocol returning MapKit-free,
`Sendable`/`Codable` DTOs: `DirectionsResponseDTO`, `RouteDTO`, and `StepDTO`.
`MKDirectionsRouteSource` is the only file that handles `MKDirections.Response`,
`MKRoute`, and `MKRoute.Step`; it extracts route metadata, coordinates, travel time,
distance, and steps into DTOs immediately. Every mapper, fixture, and adapter file
outside that source remains free of MapKit route types.

Use `withTaskCancellationHandler` to call `MKDirections.cancel()`. A small
`NSLock`-guarded `CancellableDirections` box coordinates adoption, cancellation,
and clearing of the active request. The box is narrowly marked
`@unchecked Sendable`; all mutable state is protected by the lock.

`Synchronization.Mutex` was tried first and rejected empirically: Swift 6 region
isolation rejects storing the task-isolated `MKDirections` instance in the mutex's
inout state for this case. The lock-backed box is the verified implementation, not
an assumed preference.

## Consequences

- Deterministic adapter tests inject a fake `RouteSource` and Codable DTO fixtures;
  no `MKRoute` construction or live MapKit request is required.
- MapKit's non-Sendable response objects never cross this file boundary.
- Cancellation reaches the framework operation, including the race where a task is
  cancelled before the request is adopted.
- The narrow `@unchecked Sendable` exception requires the box's state to remain
  lock-guarded; adding unguarded state would invalidate the safety argument.
- Live MapKit behavior is not proven by these Tier B tests; Tier C smoke coverage is
  still deferred.

## Alternatives considered

- **Subclass `MKRoute` for fixtures.** Rejected: superclass internals cannot be
  initialized into a valid route, the result remains non-`Sendable`, and it adds no
  Codable fixture benefit.
- **Expose MapKit types through `RouteSource`.** Rejected: it spreads framework and
  concurrency constraints through the mapper/test seam.
- **Rely on task cancellation alone.** Rejected: it does not call
  `MKDirections.cancel()` automatically.
- **Use `Synchronization.Mutex`.** Rejected after the Swift 6 region-isolation
  compiler rejected this specific task-isolated storage pattern.
