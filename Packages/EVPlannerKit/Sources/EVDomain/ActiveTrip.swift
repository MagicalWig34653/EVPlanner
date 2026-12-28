import EVCore

/// The active trip owns canonical navigation state (`ENGINEERING_BRIEF.md`).
/// `ActiveTrip` is device-local (ADR-0006) and bound to the specific
/// `revisionID` it started from. The state machine below is exactly
/// `docs/Architecture/03-DOMAIN-MODEL.md`'s `ActiveTrip.state` diagram,
/// including its explicitly-tested forbidden transitions.
public struct ActiveTrip: Sendable, Codable, Identifiable, Hashable {
    public enum State: Sendable, Codable, Hashable {
        case preparing
        case driving(legIndex: Int)
        /// `legIndex` is the leg during which this stop was reached — carried
        /// alongside `stopID` (rather than only on `driving`) so `charging`
        /// can be checked against the same leg it was approached on, and so
        /// `charging → driving` can be checked against the correct next leg
        /// (a Codex review of an earlier version of this type found both
        /// checks missing when only `stopID` was carried).
        case approachingCharger(stopID: ChargingStopID, legIndex: Int)
        case charging(stopID: ChargingStopID, legIndex: Int)
        case paused(resuming: PausableState)
        case arrived
        case abandoned
    }

    /// The subset of `State` that `paused` can resume back into, captured at
    /// the moment of pausing so `paused` doesn't need a nested optional or a
    /// duplicate representation of "which non-paused state we were in."
    public enum PausableState: Sendable, Codable, Hashable {
        case driving(legIndex: Int)
        case approachingCharger(stopID: ChargingStopID, legIndex: Int)
        case charging(stopID: ChargingStopID, legIndex: Int)

        var asState: State {
            switch self {
            case .driving(let legIndex): .driving(legIndex: legIndex)
            case .approachingCharger(let stopID, let legIndex): .approachingCharger(stopID: stopID, legIndex: legIndex)
            case .charging(let stopID, let legIndex): .charging(stopID: stopID, legIndex: legIndex)
            }
        }

        init?(state: State) {
            switch state {
            case .driving(let legIndex): self = .driving(legIndex: legIndex)
            case .approachingCharger(let stopID, let legIndex): self = .approachingCharger(stopID: stopID, legIndex: legIndex)
            case .charging(let stopID, let legIndex): self = .charging(stopID: stopID, legIndex: legIndex)
            default: return nil
            }
        }
    }

    /// Thrown by `transitioning(to:)` for any transition `isAllowed` rejects
    /// — never a silent no-op.
    public enum TransitionError: Error, Sendable, Equatable {
        case forbidden(from: State, to: State)
    }

    /// Thrown by `starting(from:)` when the source `TripPlan` cannot start
    /// navigation.
    public enum StartError: Error, Sendable, Equatable {
        case planNotPlanned(status: TripPlan.Status)
        case noHeadRevision
        case invalidLegCount(Int)
    }

    /// Thrown by `init` when `totalLegCount` is non-positive or `state`
    /// carries a `legIndex` outside `0..<totalLegCount`. A Codex review
    /// found the original version of this type only enforced these bounds
    /// inside `isAllowed`'s comparisons, which is sound *only* as long as
    /// every `ActiveTrip` was already validly constructed — the public
    /// initializer itself (and, separately, `Decodable` synthesis, which
    /// bypasses any validation living only in a custom `init` — see the
    /// custom `init(from:)` below) didn't check this, so an out-of-bounds
    /// or negative `legIndex` could be constructed directly and would then
    /// pass `isAllowed` checks that implicitly assumed it couldn't happen.
    public enum ValidationError: Error, Sendable, Equatable {
        case nonPositiveLegCount(Int)
        case legIndexOutOfBounds(Int, totalLegCount: Int)
    }

    public let id: ActiveTripID
    public let tripPlanID: TripPlanID
    public let revisionID: TripPlanRevisionID
    public private(set) var state: State

    /// `arrived` and `abandoned` trips are over; every other state is running.
    public var isFinished: Bool { state == .arrived || state == .abandoned }

    /// The number of driving legs in the bound revision's route — fixed for
    /// the life of the trip (a mid-trip leg-count change means a new
    /// revision, i.e. a replan, not a mutation of this trip). Needed to
    /// validate `charging → driving`'s leg increment and both `→ arrived`
    /// transitions against the real route shape rather than accepting them
    /// unconditionally.
    public let totalLegCount: Int

    /// Set when a remote edit to the bound plan arrives while this trip is
    /// active; cleared only by an explicit user action
    /// (`AdoptRemoteRevisionUseCase`, ADR-0006) — never silently applied.
    public var pendingRevisionID: TripPlanRevisionID?

    public init(
        id: ActiveTripID,
        tripPlanID: TripPlanID,
        revisionID: TripPlanRevisionID,
        state: State,
        totalLegCount: Int,
        pendingRevisionID: TripPlanRevisionID?
    ) throws(ValidationError) {
        if let error = Self.validate(state: state, totalLegCount: totalLegCount) {
            throw error
        }
        self.id = id
        self.tripPlanID = tripPlanID
        self.revisionID = revisionID
        self.state = state
        self.totalLegCount = totalLegCount
        self.pendingRevisionID = pendingRevisionID
    }

    private enum CodingKeys: String, CodingKey {
        case id, tripPlanID, revisionID, state, totalLegCount, pendingRevisionID
    }

    /// Custom, not synthesized: `Decodable` synthesis would bypass the
    /// validation in `init` above entirely (it assigns stored properties
    /// directly, never calling a type's own initializer), which is exactly
    /// how a Codex review found `totalLegCount`/`legIndex` bounds could be
    /// violated by data coming from persistence or sync, not just by a
    /// caller constructing one directly in code.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let decodedID = try container.decode(ActiveTripID.self, forKey: .id)
        let decodedTripPlanID = try container.decode(TripPlanID.self, forKey: .tripPlanID)
        let decodedRevisionID = try container.decode(TripPlanRevisionID.self, forKey: .revisionID)
        let decodedState = try container.decode(State.self, forKey: .state)
        let decodedTotalLegCount = try container.decode(Int.self, forKey: .totalLegCount)
        let decodedPendingRevisionID = try container.decodeIfPresent(TripPlanRevisionID.self, forKey: .pendingRevisionID)
        do {
            try self.init(
                id: decodedID,
                tripPlanID: decodedTripPlanID,
                revisionID: decodedRevisionID,
                state: decodedState,
                totalLegCount: decodedTotalLegCount,
                pendingRevisionID: decodedPendingRevisionID
            )
        } catch {
            throw DecodingError.dataCorrupted(DecodingError.Context(
                codingPath: decoder.codingPath,
                debugDescription: "Invalid ActiveTrip state/totalLegCount",
                underlyingError: error
            ))
        }
    }

    /// `legIndex` bounds only — the transition-graph shape itself is
    /// `isAllowed`'s job, not this. `.preparing`/`.arrived`/`.abandoned`
    /// carry no `legIndex` and are always valid once `totalLegCount > 0`.
    private static func validate(state: State, totalLegCount: Int) -> ValidationError? {
        guard totalLegCount > 0 else { return .nonPositiveLegCount(totalLegCount) }

        func checkBounds(_ legIndex: Int) -> ValidationError? {
            (0..<totalLegCount).contains(legIndex) ? nil : .legIndexOutOfBounds(legIndex, totalLegCount: totalLegCount)
        }

        switch state {
        case .preparing, .arrived, .abandoned:
            return nil
        case .driving(let legIndex), .approachingCharger(_, let legIndex), .charging(_, let legIndex):
            return checkBounds(legIndex)
        case .paused(let resuming):
            switch resuming {
            case .driving(let legIndex), .approachingCharger(_, let legIndex), .charging(_, let legIndex):
                return checkBounds(legIndex)
            }
        }
    }

    /// Starting navigation from a `TripPlan` whose `headRevisionID` is `nil`
    /// (nothing planned yet), whose `status` isn't `.planned`, or with a
    /// non-positive `totalLegCount`, is explicitly forbidden
    /// (`03-DOMAIN-MODEL.md`) rather than producing an `ActiveTrip` bound to
    /// a meaningless revision or route.
    public static func starting(
        from plan: TripPlan,
        totalLegCount: Int,
        id: ActiveTripID = ActiveTripID()
    ) throws(StartError) -> ActiveTrip {
        guard plan.status == .planned else {
            throw .planNotPlanned(status: plan.status)
        }
        guard let headRevisionID = plan.headRevisionID else {
            throw .noHeadRevision
        }
        guard totalLegCount > 0 else {
            throw .invalidLegCount(totalLegCount)
        }
        // `.preparing` carries no legIndex, so `init`'s validation cannot
        // fail here given `totalLegCount > 0` was just checked above —
        // `try!` documents that this is provably safe, not unchecked.
        return try! ActiveTrip(
            id: id,
            tripPlanID: plan.id,
            revisionID: headRevisionID,
            state: .preparing,
            totalLegCount: totalLegCount,
            pendingRevisionID: nil
        )
    }

    /// Returns a copy of `self` with `state` set to `newState`, if the
    /// transition is allowed; throws `TransitionError.forbidden` otherwise.
    public func transitioning(to newState: State) throws(TransitionError) -> ActiveTrip {
        guard isAllowed(from: state, to: newState) else {
            throw .forbidden(from: state, to: newState)
        }
        var copy = self
        copy.state = newState
        return copy
    }

    /// Returns a copy bound to a newly appended frozen plan revision,
    /// resuming at the start of that new plan's remaining route. This is
    /// intentionally separate from `transitioning(to:)`: an explicit
    /// user-requested replan changes which route is being followed, not a
    /// step in the ordinary trip state machine.
    ///
    /// `totalLegCount` is replaced, never carried over from `self` (Codex
    /// review, Slice 10 — a re-plan can produce a different number of
    /// charging stops than the trip started with; keeping the OLD
    /// `totalLegCount` while only swapping `revisionID` left this value
    /// silently describing the wrong route, which could reject legitimate
    /// later transitions or allow arrival too early). `state` resets to
    /// `.driving(legIndex: 0)` for the same reason: the new plan describes
    /// the REMAINING route computed from the current position, not a
    /// continuation of whatever leg/charging step the trip was on before —
    /// there is no meaningful way to map an old mid-trip state onto an
    /// unrelated new plan's leg numbering.
    ///
    /// `totalLegCount` must be positive for `init`'s validation to succeed;
    /// callers derive it as `chargingStopCount + 1`, which is always at
    /// least 1, so this is provably safe and does not need to propagate a
    /// validation error.
    public func rebound(toRevision revisionID: TripPlanRevisionID, totalLegCount: Int) -> ActiveTrip {
        return try! ActiveTrip(
            id: id,
            tripPlanID: tripPlanID,
            revisionID: revisionID,
            state: .driving(legIndex: 0),
            totalLegCount: totalLegCount,
            pendingRevisionID: pendingRevisionID
        )
    }

    /// `preparing → driving(0) → approachingCharger(stopID, sameLeg) →
    /// charging(sameStopID, sameLeg) → driving(leg + 1)`, with `driving →
    /// arrived`/`charging → arrived` allowed only on the last leg (the
    /// diagram's "or arrived, if last leg" / "driving(last) → arrived");
    /// `{driving, approachingCharger, charging} → paused → (same state)`;
    /// `{any non-terminal, including paused} → abandoned`. `abandoned`/
    /// `arrived` are terminal.
    private func isAllowed(from: State, to: State) -> Bool {
        if from == .abandoned || from == .arrived {
            return false // terminal — no outgoing transitions at all
        }

        if to == .abandoned {
            return true // {any non-terminal} -> abandoned, including from .paused
        }

        if case .paused(let resuming) = to {
            guard let expected = PausableState(state: from) else { return false }
            return expected == resuming
        }

        if case .paused(let resuming) = from {
            return to == resuming.asState
        }

        let lastLegIndex = totalLegCount - 1

        switch (from, to) {
        case (.preparing, .driving(let legIndex)):
            return legIndex == 0

        case (.driving(let legIndex), .approachingCharger(_, let approachLegIndex)):
            return approachLegIndex == legIndex

        case (.approachingCharger(let approachStopID, let approachLegIndex), .charging(let chargingStopID, let chargingLegIndex)):
            return chargingStopID == approachStopID && chargingLegIndex == approachLegIndex

        case (.charging(_, let legIndex), .driving(let nextLegIndex)):
            // `legIndex + 1` cannot overflow: `init`'s `validate(state:
            // totalLegCount:)` already guarantees `legIndex < totalLegCount`
            // for any `ActiveTrip` that exists at all, and `totalLegCount`
            // is a real route's leg count, nowhere near `Int.max`.
            return nextLegIndex == legIndex + 1 && nextLegIndex <= lastLegIndex

        case (.charging(_, let legIndex), .arrived):
            return legIndex == lastLegIndex

        case (.driving(let legIndex), .arrived):
            return legIndex == lastLegIndex

        default:
            return false
        }
    }
}
