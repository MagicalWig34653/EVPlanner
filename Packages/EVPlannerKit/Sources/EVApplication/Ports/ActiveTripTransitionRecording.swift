import EVDomain

/// Persists an `ActiveTrip` state transition together with the
/// `TripCheckpoint` that records it, with an optimistic-concurrency check
/// against the currently-persisted trip. `checkpoint` must actually
/// describe `trip` (matching plan, active-trip id, revision, and state) —
/// enforced up front, since a mismatched pair would otherwise persist
/// internally incoherent data (Codex stop-hook review, Slice 10, round 6).
///
/// This is **not** a single cross-store atomic transaction, and must never
/// be documented or relied upon as one: `EVPersistence`'s `ActiveTripRecord`
/// and `TripCheckpointRecord` live in two different `ModelConfiguration`s
/// (`LocalStore`/`SyncedStore`), each backed by its own on-disk store, and
/// no API commits two different SwiftData configurations as one indivisible
/// write (Codex stop-hook review, Slice 10, round 2 — an earlier version of
/// this doc comment overclaimed exactly that). The implementation commits
/// the trip transition first, then the checkpoint, as two explicitly-
/// ordered separate saves: a failure between them leaves the transitioned
/// `ActiveTrip` durable (satisfying this app's same-device resume
/// guarantee, `04-PERSISTENCE-AND-SYNC.md`) with its `TripCheckpoint` at
/// most one transition behind — never corrupted, and never silently
/// swallowed, since the failure still throws to the caller. Both the
/// optimistic-concurrency check and the checkpoint pre-condition are
/// validated before either save, so a caller error never leaves a
/// half-applied write behind.
///
/// `expectingPrevious` closes a second race the original review found: two
/// concurrent callers can each read the same starting `ActiveTrip`,
/// independently validate a different transition against it, and both
/// attempt to persist — without a check at the persistence layer itself,
/// whichever call's `recordTransition` happens to execute second would
/// silently overwrite the first's already-durable result with a stale
/// value, since an in-memory-only check (e.g. on `ActiveTripSession`) can't
/// protect data that never went through that actor. Implemented by
/// `EVPersistence`, which fetches the currently-persisted trip and requires
/// it to equal `expectingPrevious` — the fetch-compare-write sequence is
/// itself serialized by `PersistenceStore` being a single `@ModelActor`.
///
/// A persisted trip that does *not* equal `expectingPrevious` is not
/// automatically a conflict, though: it is also what a caller sees when
/// retrying its own prior call after that call's checkpoint save failed,
/// since the trip half had already committed. Distinguishing "a genuine
/// retry of this call" from "a different, conflicting concurrent caller"
/// cannot be done from the trip value alone — two independent callers can
/// legitimately compute an equal target `ActiveTrip` from the same starting
/// point while building two different `TripCheckpoint`s, and only one of
/// those checkpoints may be allowed to land (Codex stop-hook review,
/// Slice 10, round 4 — an earlier version of this contract accepted
/// `persistedPrevious == trip` unconditionally, which let exactly that
/// second, conflicting caller through as if it were a retry). The
/// implementation instead treats the `checkpoint` argument as the retry's
/// identity token: a genuine retry is "the same call, with the same
/// arguments," so it is defined by the caller still holding the identical
/// `TripCheckpoint` value it failed to save the first time. This is decided
/// by a global lookup on the checkpoint's own id, plus a scan of every
/// checkpoint recorded for the plan for a conflicting description of the
/// same transition — never by picking a single "most recent" checkpoint: a
/// caller-supplied `recordedAt` timestamp has no monotonicity or uniqueness
/// guarantee, so sorting on it to find "the latest" can pick the wrong
/// checkpoint entirely (Codex stop-hook review, Slice 10, round 6). See
/// `PersistenceStore.recordTransition`'s own doc comment for the exact
/// check this implies, and for a documented,
/// accepted limitation (Codex stop-hook review, Slice 10, round 7): if the
/// original caller's own checkpoint save is the specific write that
/// failed, a second, genuinely independent caller racing in with an equal
/// target and expectation but its own different checkpoint can still win
/// the transition, correctly leaving the original caller's retry rejected
/// as a conflict against it. This never corrupts or duplicates data —
/// whichever checkpoint lands first for a transition wins — but is not a
/// concern this codebase can currently exercise regardless, since
/// `PersistenceStore` has exactly one real caller path (the single
/// `@MainActor`-serialized `ActiveTripModel`).
public protocol ActiveTripTransitionRecording: Sendable {
    func recordTransition(_ trip: ActiveTrip, checkpoint: TripCheckpoint, expectingPrevious: ActiveTrip?) async throws
}

/// Thrown by `recordTransition` when the transition cannot be applied as a
/// genuine conflict: the persisted trip matches neither `expectingPrevious`
/// nor a retry of this exact call (see the protocol's own doc comment for
/// the full three-way check). Defined here, in `EVApplication`, rather than
/// in `EVPersistence`'s own error type, so a use case can catch it without
/// depending on the adapter module that actually threw it (the same
/// pattern `DirectionsError`/`ReverseGeocodingError` already use).
public enum ActiveTripTransitionError: Error, Sendable, Equatable {
    case staleActiveTrip
}
