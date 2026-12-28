import EVDomain
import Foundation

/// Owns the canonical, in-memory state of the trip currently being navigated.
public actor ActiveTripSession {
    /// A trip and its live progress observed together, never separately —
    /// a subscriber that read `currentTrip` and `currentProgress` via two
    /// separate actor calls could interleave with another update between
    /// them, pairing a trip event with the wrong progress (Codex review,
    /// Slice 10).
    public struct Snapshot: Sendable, Equatable {
        public let trip: ActiveTrip?
        public let progress: NavigationProgress?

        public init(trip: ActiveTrip?, progress: NavigationProgress?) {
            self.trip = trip
            self.progress = progress
        }
    }

    public private(set) var currentTrip: ActiveTrip?
    public private(set) var currentProgress: NavigationProgress?

    private var continuations: [UUID: AsyncStream<Snapshot>.Continuation] = [:]

    private var isStarting = false

    public init() {}

    /// Claims the single start slot. `false` while a trip is running or
    /// another start is under way. Every `true` needs an `endStart()`.
    func beginStart() -> Bool {
        guard !isStarting, currentTrip?.isFinished ?? true else { return false }
        isStarting = true
        return true
    }

    func endStart() {
        isStarting = false
    }

    /// Thrown by `update(expecting:trip:progress:)` when `currentTrip` no
    /// longer matches what the caller last read.
    public enum UpdateError: Error, Sendable, Equatable {
        case staleTrip
    }

    /// Installs a trip as the current trip, replacing any existing session.
    public func install(_ trip: ActiveTrip, progress: NavigationProgress? = nil) {
        currentTrip = trip
        currentProgress = progress
        broadcast()
    }

    /// Replaces the current trip and, when supplied, its live progress —
    /// unconditionally, with no check against what the caller last read.
    /// Reserved for callers where an overwrite race is not a concern (e.g.
    /// installing on resume). `update(expecting:trip:progress:)` is the
    /// checked alternative for callers whose own validation depended on a
    /// specific prior state (`RecordCheckpointUseCase`).
    public func update(trip: ActiveTrip, progress: NavigationProgress?) {
        currentTrip = trip
        if let progress {
            currentProgress = progress
        }
        broadcast()
    }

    /// Optimistic-concurrency update: succeeds only if `currentTrip` still
    /// equals `expected`. A caller's own read-validate-persist sequence
    /// spans several `await` suspension points outside this actor's
    /// isolation (persistence I/O), so two concurrent callers (e.g. a rapid
    /// pause immediately followed by abandon) could otherwise both validate
    /// a transition against the same starting state and have whichever
    /// persists last silently win, discarding the other's already-durable
    /// change from this session's view (Codex review, Slice 10). This
    /// converts that race into a detectable, typed failure instead of a
    /// silent lost update — the same "never silently overwritten"
    /// discipline ADR-0006 already applies to revision conflicts.
    public func update(
        expecting expected: ActiveTrip?,
        trip: ActiveTrip,
        progress: NavigationProgress?
    ) throws(UpdateError) {
        guard currentTrip == expected else {
            throw .staleTrip
        }
        currentTrip = trip
        if let progress {
            currentProgress = progress
        }
        broadcast()
    }

    /// Clears both the current trip and its live progress.
    public func clear() {
        currentTrip = nil
        currentProgress = nil
        broadcast()
    }

    /// Returns a stream that immediately emits the current snapshot and
    /// then every subsequent change.
    ///
    /// Each subscriber receives its own continuation. A single stored
    /// continuation would let a second iPad or macOS scene silently replace
    /// and orphan the first scene's subscription, so all active
    /// continuations are retained and broadcast to until their streams
    /// terminate.
    public func updates() -> AsyncStream<Snapshot> {
        let id = UUID()
        return AsyncStream { continuation in
            continuations[id] = continuation
            continuation.yield(Snapshot(trip: currentTrip, progress: currentProgress))
            continuation.onTermination = { [weak self] _ in
                Task { await self?.removeContinuation(id: id) }
            }
        }
    }

    private func broadcast() {
        let snapshot = Snapshot(trip: currentTrip, progress: currentProgress)
        for continuation in continuations.values {
            continuation.yield(snapshot)
        }
    }

    private func removeContinuation(id: UUID) {
        continuations[id] = nil
    }
}
