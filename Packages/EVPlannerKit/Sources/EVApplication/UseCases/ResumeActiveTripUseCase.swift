import EVDomain

public struct ResumeActiveTripUseCase: Sendable {
    private let tripPlans: TripPlanRepository
    private let activeTrips: ActiveTripRepository
    private let session: ActiveTripSession

    public init(
        tripPlans: TripPlanRepository,
        activeTrips: ActiveTripRepository,
        session: ActiveTripSession
    ) {
        self.tripPlans = tripPlans
        self.activeTrips = activeTrips
        self.session = session
    }

    /// Returns `nil` when there is nothing durable to resume.
    ///
    /// Also repairs the store: at most one plan stays active. Plans whose trip
    /// is over or missing are completed, as are all but the newest of several
    /// running trips (earlier builds left such plans behind). Trips are
    /// device-local and sync is off, so a missing trip is not running elsewhere.
    @discardableResult
    public func resume() async throws -> ActiveTrip? {
        let activePlans = try await tripPlans.fetchAllPlans()
            .filter { $0.status == .active }
            .sorted { $0.createdAt > $1.createdAt }
        var running: ActiveTrip?
        for plan in activePlans {
            if running == nil,
               let trip = try await activeTrips.fetchActiveTrip(forPlan: plan.id),
               !trip.isFinished {
                running = trip
            } else {
                // Retried on the next load; must not cost the running trip.
                try? await tripPlans.completePlan(id: plan.id)
            }
        }
        if let running { await session.install(running) }
        return running
    }
}
