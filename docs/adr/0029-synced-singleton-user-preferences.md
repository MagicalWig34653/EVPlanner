# ADR-0029: Synced Singleton User Preferences

Status: Accepted

## Context

Navigation defaults and map appearance are user-authored preferences shared by
several features. They need one source of truth, real first-launch defaults, and
persistence without turning individual controls into unrelated records.

Unlike `VehicleProfile`, `PersonalTariff`, `TripPlan`, and the other persisted
domain aggregates, `EVDomain.UserPreferences` is not a collection element. There
is exactly one preferences value, composed of `NavigationPreferences` and
`MapPreferences`, so inventing an aggregate identifier per save would permit
duplicate settings rows with no meaningful identity.

## Decision

Persist `UserPreferences` as one `UserPreferencesRecord` at a fixed,
well-known `singletonID`. `PersistenceStore.fetchPreferences()` returns
`UserPreferences()` when that row does not yet exist; those defaults are the
true first-launch state. `save(_:)` updates the singleton row or creates it once.

Register `UserPreferencesRecord` in
`PersistenceContainerFactory.syncedRecordTypes`. Preferences are personal,
user-authored data in the same category as `VehicleProfileRecord` and
`PersonalTariffRecord`, not device-local runtime or provider-cache state. They
therefore belong in `SyncedStore`, even though CloudKit remains disabled in the
current container configuration.

Navigation preferences are behavior, not display-only settings:

- `minimumStateOfCharge` and `minimumStationPower` populate
  `PlannerConstraint` in `AppRootView.planFullTrip()`.
- `avoidsTolls` and `avoidsHighways` flow through `RouteRequest`,
  `MapKitDirectionsAdapter`, and `RouteQuery` to
  `MKDirections.Request.tollPreference` and `.highwayPreference`.
- No ferry-avoidance preference is exposed because the installed MapKit SDK's
  `MKDirections.Request` has no equivalent ferry API.

Adding the two avoidance flags to `RouteRequest` requires no persistence
payload-schema version bump: no `EVPersistence` record encodes `RouteRequest`.
Persisted plan revisions contain the resulting route and frozen planning
constraint, not the original request.

## Consequences

- Every feature reads and writes one coherent preferences aggregate, and map
  edits can synchronize live with the Profile settings screen.
- A fixed record identity prevents multiple preference rows while preserving
  SwiftData's UUID-based record shape.
- The singleton is the sole exception to the persistence model's usual
  one-record-per-aggregate-instance rule.
- Future CloudKit enablement can sync these personal settings with the other
  `SyncedStore` records; they are not mixed with local active-trip or charging
  cache state.
- The global minimum state of charge intentionally supersedes
  `VehicleProfile.defaultReserve` when `AppRootView` builds a new plan.

## Alternatives considered

- **Store one row per preference field.** Rejected: it fragments an atomic
  user-settings value and complicates validation, loading, and synchronization.
- **Create a new record ID on every save.** Rejected: `UserPreferences` is one
  value, not a collection, so multiple identities have no domain meaning.
- **Place preferences in `LocalStore`.** Rejected: map and navigation choices
  are authored personal data, unlike device-local runtime state and expiring
  provider caches.
- **Expose an inert ferry toggle.** Rejected: MapKit provides no API with which
  to honor it, so the control would promise behavior the routing adapter cannot
  deliver.
