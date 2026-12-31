import Foundation
import Observation
import EVApplication
import EVCore
import EVDomain

@MainActor
@Observable
public final class ActiveTripModel {
    public enum State: Sendable, Equatable {
        case noActiveTrip
        case active(ActiveTrip, NavigationProgress?)
        case failed(String)
    }

    public private(set) var state: State = .noActiveTrip
    private var latest = ActiveTripSession.Snapshot(trip: nil, progress: nil)

    /// True while a trip is under way, even when `state` shows a failure.
    public var isTripRunning: Bool { latest.trip?.isFinished == false }

    /// The revision the current trip drives, until the trip is cleared.
    public var tripRevisionID: TripPlanRevisionID? { latest.trip?.revisionID }

    private let session: ActiveTripSession
    private let startNavigation: StartNavigationUseCase
    private let recordCheckpoint: RecordCheckpointUseCase
    private let resumeActiveTrip: ResumeActiveTripUseCase
    private let replanFromCheckpoint: ReplanFromCheckpointUseCase
    @ObservationIgnored private var subscriptionTask: Task<Void, Never>?

    public init(
        session: ActiveTripSession,
        startNavigation: StartNavigationUseCase,
        recordCheckpoint: RecordCheckpointUseCase,
        resumeActiveTrip: ResumeActiveTripUseCase,
        replanFromCheckpoint: ReplanFromCheckpointUseCase
    ) {
        self.session = session
        self.startNavigation = startNavigation
        self.recordCheckpoint = recordCheckpoint
        self.resumeActiveTrip = resumeActiveTrip
        self.replanFromCheckpoint = replanFromCheckpoint
        subscribe()
    }

    /// Internal fixture initializer keeps previews deterministic and avoids
    /// starting a session subscription for static preview state.
    init(
        session: ActiveTripSession,
        startNavigation: StartNavigationUseCase,
        recordCheckpoint: RecordCheckpointUseCase,
        resumeActiveTrip: ResumeActiveTripUseCase,
        replanFromCheckpoint: ReplanFromCheckpointUseCase,
        previewState: State
    ) {
        self.session = session
        self.startNavigation = startNavigation
        self.recordCheckpoint = recordCheckpoint
        self.resumeActiveTrip = resumeActiveTrip
        self.replanFromCheckpoint = replanFromCheckpoint
        self.state = previewState
    }

    deinit {
        // Task cancellation is thread-safe and nonisolated. Unlike invoking
        // any other main-actor API here, cancelling this stored handle is safe
        // from nonisolated deinit and lets AsyncStream remove its continuation.
        subscriptionTask?.cancel()
    }

    public func start(planID: TripPlanID) async {
        do {
            _ = try await startNavigation.start(planID: planID)
        } catch let error as StartNavigationUseCase.StartNavigationError {
            state = .failed(Self.message(for: error))
        } catch {
            state = .failed(Self.unexpectedMessage)
        }
    }

    public func resume() async {
        do {
            let trip = try await resumeActiveTrip.resume()
            if trip == nil { state = .noActiveTrip }
        } catch {
            state = .failed(Self.unexpectedMessage)
        }
    }

    public func pause() async {
        guard case let .active(trip, progress) = state,
              let resumable = Self.pausableState(for: trip.state) else { return }
        await record(newState: .paused(resuming: resumable), progress: progress)
    }

    public func resumeFromPause() async {
        guard case let .active(trip, progress) = state,
              case let .paused(resuming) = trip.state else { return }
        await record(newState: Self.activeState(for: resuming), progress: progress)
    }

    public func abandon() async {
        guard case let .active(_, progress) = state else { return }
        await record(newState: .abandoned, progress: progress)
    }

    /// Clears a trip that has reached a terminal state (`.arrived`/
    /// `.abandoned`), returning the shell to the planning flow. Without this,
    /// a finished trip stayed installed in `ActiveTripSession` forever —
    /// `ActiveTripActionBar` intentionally shows no controls for a terminal
    /// state, so nothing else could ever clear it (review finding, map-first
    /// shell integration: "arrived or abandoned trips permanently monopolize
    /// the shell"). A no-op for any non-terminal state, so it is safe to wire
    /// to a control that is always visible once a trip exists.
    public func dismissCompletedTrip() async {
        guard case let .active(trip, _) = state,
              trip.isFinished
        else { return }
        await session.clear()
    }

    /// Shows the "already running" failure without persisting a new plan.
    public func refuseStart() {
        state = .failed(Self.message(for: .tripAlreadyRunning))
    }

    /// Leaves a `.failed` state: back to the running trip if there is one,
    /// otherwise to the planning flow.
    /// Without this, any failure (a `start(planID:)` that fails after a plan
    /// was already persisted, or a `resume()` that cannot read the
    /// store) left `NavigationSheetView` showing a permanent, unrecoverable
    /// error with no way back to search or route planning short of
    /// relaunching the app (review finding: "`.failed` state takes
    /// permanent navigation precedence ... user cannot return to planning").
    /// A no-op outside `.failed`, so it is safe to wire to a control that is
    /// always visible on that state.
    public func clearFailure() {
        guard case .failed = state else { return }
        state = isTripRunning ? Self.state(for: latest) : .noActiveTrip
    }

    public func replanFromCurrentLocation(coordinate: Coordinate, currentSoC: StateOfCharge) async {
        do {
            _ = try await replanFromCheckpoint.replan(
                currentCoordinate: coordinate,
                currentSoC: currentSoC,
                asOf: Date()
            )
        } catch let error as ReplanFromCheckpointUseCase.ReplanError {
            state = .failed(Self.message(for: error))
        } catch {
            state = .failed(Self.unexpectedMessage)
        }
    }

    private func subscribe() {
        subscriptionTask = Task { [weak self, session] in
            let updates = await session.updates()
            // Each `Snapshot` already pairs a trip with its progress as of
            // the same session mutation, so no separate `currentProgress`
            // fetch is needed here — a second, independent actor call could
            // otherwise observe a later update than the trip just received
            // (Codex review, Slice 10).
            for await snapshot in updates {
                guard !Task.isCancelled, let self else { return }
                latest = snapshot
                state = Self.state(for: snapshot)
            }
        }
    }

    private static func state(for snapshot: ActiveTripSession.Snapshot) -> State {
        snapshot.trip.map { .active($0, snapshot.progress) } ?? .noActiveTrip
    }

    private func record(newState: ActiveTrip.State, progress: NavigationProgress?) async {
        do {
            _ = try await recordCheckpoint.record(newState: newState, progress: progress, recordedAt: Date())
        } catch let error as RecordCheckpointUseCase.RecordCheckpointError {
            state = .failed(Self.message(for: error))
        } catch {
            state = .failed(Self.unexpectedMessage)
        }
    }

    private static func pausableState(for state: ActiveTrip.State) -> ActiveTrip.PausableState? {
        switch state {
        case let .driving(legIndex): .driving(legIndex: legIndex)
        case let .approachingCharger(stopID, legIndex): .approachingCharger(stopID: stopID, legIndex: legIndex)
        case let .charging(stopID, legIndex): .charging(stopID: stopID, legIndex: legIndex)
        default: nil
        }
    }

    private static func activeState(for state: ActiveTrip.PausableState) -> ActiveTrip.State {
        switch state {
        case let .driving(legIndex): .driving(legIndex: legIndex)
        case let .approachingCharger(stopID, legIndex): .approachingCharger(stopID: stopID, legIndex: legIndex)
        case let .charging(stopID, legIndex): .charging(stopID: stopID, legIndex: legIndex)
        }
    }

    private static let unexpectedMessage = String(localized: "activeTrip.failure.unexpected", bundle: .module)

    static func message(for error: StartNavigationUseCase.StartNavigationError) -> String {
        switch error {
        case .tripAlreadyRunning: String(localized: "activeTrip.failure.start.alreadyRunning", bundle: .module)
        case .tripPlanNotFound: String(localized: "activeTrip.failure.start.planNotFound", bundle: .module)
        case .noFrozenPlanAttached: String(localized: "activeTrip.failure.start.noFrozenPlan", bundle: .module)
        case .planStartFailed(.planNotPlanned): String(localized: "activeTrip.failure.start.planNotPlanned", bundle: .module)
        case .planStartFailed(.noHeadRevision): String(localized: "activeTrip.failure.start.noHeadRevision", bundle: .module)
        case .planStartFailed(.invalidLegCount): String(localized: "activeTrip.failure.start.invalidLegCount", bundle: .module)
        case .planTransitionFailed: String(localized: "activeTrip.failure.start.transition", bundle: .module)
        }
    }

    static func message(for error: RecordCheckpointUseCase.RecordCheckpointError) -> String {
        switch error {
        case .noActiveTrip: String(localized: "activeTrip.failure.checkpoint.noTrip", bundle: .module)
        case .transitionForbidden: String(localized: "activeTrip.failure.checkpoint.transition", bundle: .module)
        case .concurrentModification: String(localized: "activeTrip.failure.checkpoint.concurrentModification", bundle: .module)
        }
    }

    static func message(for error: ReplanFromCheckpointUseCase.ReplanError) -> String {
        switch error {
        case .noActiveTrip: String(localized: "activeTrip.failure.replan.noTrip", bundle: .module)
        case .originalRevisionNotFound: String(localized: "activeTrip.failure.replan.revisionNotFound", bundle: .module)
        case .noFrozenPlanOnOriginalRevision: String(localized: "activeTrip.failure.replan.noFrozenPlan", bundle: .module)
        case .planningFailed(.vehicleProfileNotFound): String(localized: "activeTrip.failure.replan.vehicleNotFound", bundle: .module)
        case .planningFailed(.noRouteFound): String(localized: "activeTrip.failure.replan.noRoute", bundle: .module)
        }
    }
}
