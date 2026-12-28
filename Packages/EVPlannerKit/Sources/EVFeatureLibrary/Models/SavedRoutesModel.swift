import Observation
import EVApplication
import EVCore
import EVDomain

@MainActor
@Observable
public final class SavedRoutesModel {
    public struct SavedRouteSummary: Sendable, Equatable, Identifiable {
        public let plan: TripPlan
        public let stopCount: Int?
        public let travelTime: Duration?
        public var id: TripPlanID { plan.id }
    }
    public enum State: Sendable, Equatable {
        case idle
        case loading
        case loaded
        case failed(String)
    }

    public private(set) var state: State = .idle
    /// Set when a start was refused because another trip is running.
    public var showsTripRunningNotice = false
    public private(set) var plans: [TripPlan] = []
    public private(set) var summaries: [SavedRouteSummary] = []
    private let repository: TripPlanRepository
    private let startNavigation: StartNavigationUseCase?

    public init(repository: TripPlanRepository, startNavigation: StartNavigationUseCase? = nil) {
        self.repository = repository
        self.startNavigation = startNavigation
    }

    public func load() async {
        // A reload keeps the current list on screen.
        if state != .loaded { state = .loading }
        do {
            plans = try await repository.fetchAllPlans().sorted { $0.updatedAt > $1.updatedAt }
            var loaded: [SavedRouteSummary] = []
            for plan in plans {
                let revision = try await revision(for: plan)
                loaded.append(SavedRouteSummary(plan: plan, stopCount: revision?.optimizerResult?.plan.count, travelTime: revision?.route?.expectedTravelTime))
            }
            summaries = loaded
            state = .loaded
        } catch is CancellationError {
            state = .idle
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    /// One plan's head-revision fetch failing (a corrupt/legacy revision, a
    /// transient persistence error) must not fail the entire saved-routes
    /// list - only `fetchAllPlans()` itself is allowed to do that. Degrades
    /// just this one row to the date/status fallback instead (stop-time
    /// review finding: "all-or-nothing loading regression" - `load()`
    /// previously let any single `fetchRevision` throw take down the whole
    /// already-successfully-fetched list). Cancellation still propagates to
    /// `load()`'s own handling rather than being swallowed as "no revision."
    private func revision(for plan: TripPlan) async throws -> TripPlanRevision? {
        guard let revisionID = plan.headRevisionID else { return nil }
        do {
            return try await repository.fetchRevision(id: revisionID)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            return nil
        }
    }

    public func delete(id: TripPlanID) async {
        do {
            // The row may predate a start: never delete a running trip's plan.
            if try await repository.fetchPlan(id: id)?.status == .active {
                await load()
                return
            }
            try await repository.deletePlan(id: id)
            plans.removeAll { $0.id == id }
            summaries.removeAll { $0.id == id }
            state = .loaded
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    public func start(id: TripPlanID) async {
        guard let startNavigation else { return }
        do {
            _ = try await startNavigation.start(planID: id)
            await load()
        } catch StartNavigationUseCase.StartNavigationError.tripAlreadyRunning {
            showsTripRunningNotice = true
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    public var canStartNavigation: Bool { startNavigation != nil }
}
