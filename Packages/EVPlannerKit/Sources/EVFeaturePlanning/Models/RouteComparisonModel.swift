import Observation
import EVApplication
import EVCore
import EVDomain

@MainActor
@Observable
public final class RouteComparisonModel {
    public enum State: Sendable, Equatable {
        case idle
        case planning
        case loaded(PlanTripUseCase.Outcome)
        case failed(PlanningFailure)
    }

    public private(set) var state: State = .idle
    public private(set) var selectedProfileID: String?
    /// The alternative being planned right now. The loaded outcome stays on
    /// screen until it is ready, so lines and result change together.
    public private(set) var pendingRouteID: RouteCandidateID?
    /// Why the last chosen alternative could not be planned.
    public private(set) var routeSelectionFailure: PlanningFailure?

    private let planTrip: PlanTripUseCase
    @ObservationIgnored private var planningTask: Task<Void, Never>?
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var inputs: (request: RouteRequest, startSoC: StateOfCharge, constraint: PlannerConstraint)?

    public init(planTrip: PlanTripUseCase) {
        self.planTrip = planTrip
    }

    /// Internal fixture initializer keeps previews deterministic without
    /// exposing production mutation APIs.
    init(planTrip: PlanTripUseCase, previewState: State, selectedProfileID: String? = nil) {
        self.planTrip = planTrip
        self.state = previewState
        self.selectedProfileID = selectedProfileID
    }

    public func plan(request: RouteRequest, startSoC: StateOfCharge, constraint: PlannerConstraint) {
        planningTask?.cancel()
        generation += 1
        let generation = generation
        inputs = (request, startSoC, constraint)
        pendingRouteID = nil
        routeSelectionFailure = nil
        state = .planning

        planningTask = Task { [weak self] in
            guard let self else { return }
            do {
                let outcome = try await planTrip.plan(request: request, startSoC: startSoC, constraint: constraint)
                guard generation == self.generation else { return }
                show(outcome)
            } catch is CancellationError {
                guard generation == self.generation else { return }
                state = .idle
            } catch {
                guard generation == self.generation else { return }
                state = .failed(Self.failure(for: error))
            }
        }
    }

    /// Plans an alternative of the loaded routes. It is selected only once it
    /// has a plan; on failure the previous selection stays.
    public func selectRoute(id: RouteCandidateID) {
        guard case let .loaded(outcome) = state, let inputs, id != pendingRouteID else { return }
        planningTask?.cancel()
        generation += 1
        let generation = generation
        routeSelectionFailure = nil
        guard id != outcome.selectedRouteID else {
            pendingRouteID = nil
            return
        }
        pendingRouteID = id

        planningTask = Task { [weak self] in
            guard let self else { return }
            do {
                let next = try await planTrip.plan(
                    routeID: id, of: outcome,
                    request: inputs.request, startSoC: inputs.startSoC, constraint: inputs.constraint
                )
                guard generation == self.generation else { return }
                pendingRouteID = nil
                let shown = next.results.first { $0.profile.id == selectedProfileID } ?? next.results.first
                // A route without a charging plan must not replace one that has it.
                guard shown?.optimizerResult.infeasible != true else {
                    routeSelectionFailure = .alternativeHasNoChargingPlan
                    return
                }
                show(next)
            } catch is CancellationError {
                guard generation == self.generation else { return }
                pendingRouteID = nil
            } catch {
                guard generation == self.generation else { return }
                pendingRouteID = nil
                routeSelectionFailure = Self.failure(for: error)
            }
        }
    }

    /// Forgets the planned routes, e.g. once a trip has ended.
    public func reset() {
        planningTask?.cancel()
        generation += 1
        inputs = nil
        pendingRouteID = nil
        routeSelectionFailure = nil
        state = .idle
    }

    public func selectProfile(id: String) {
        selectedProfileID = id
    }

    private func show(_ outcome: PlanTripUseCase.Outcome) {
        state = .loaded(outcome)
        if !outcome.results.contains(where: { $0.profile.id == selectedProfileID }) {
            selectedProfileID = outcome.results.first?.profile.id
        }
    }

    private static func failure(for error: Error) -> PlanningFailure {
        switch error {
        case let error as PlanTripUseCase.PlanTripError: PlanningFailure(error)
        case let error as DirectionsError: PlanningFailure(error)
        // A failed country lookup for the stations has the same remedy for the user.
        case is ChargingStationError, is ReverseGeocodingError: .chargingStationsUnavailable
        default: .unexpected(error.localizedDescription)
        }
    }
}
