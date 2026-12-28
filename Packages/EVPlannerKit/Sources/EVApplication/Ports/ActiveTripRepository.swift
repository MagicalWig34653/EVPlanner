import EVCore
import EVDomain

/// CRUD for `ActiveTrip` (`LocalStore` — never synced, ADR-0006/
/// `04-PERSISTENCE-AND-SYNC.md`'s "Why ActiveTrip stays local"). Implemented by
/// `EVPersistence`.
///
/// Live observation (an `AsyncSequence` of state changes) is deliberately not
/// part of this port yet — the only consumer that needs it is Slice 10's
/// `ActiveTripSession` actor, which doesn't exist yet; adding it speculatively
/// here would be exactly the "no work on later slices" scope creep this
/// project's prior slices have consistently avoided. This port covers durable
/// storage only: save-on-transition and resume-after-relaunch.
public protocol ActiveTripRepository: Sendable {
    func save(_ trip: ActiveTrip) async throws
    func fetch(id: ActiveTripID) async throws -> ActiveTrip?
    func fetchActiveTrip(forPlan planID: TripPlanID) async throws -> ActiveTrip?
    func delete(id: ActiveTripID) async throws
}
