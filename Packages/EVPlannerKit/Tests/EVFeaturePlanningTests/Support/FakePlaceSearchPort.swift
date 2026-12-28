import EVApplication
import EVCore
import EVDomain

actor FakePlaceSearchPort: PlaceSearchPort {
    struct Call: Sendable, Equatable {
        let query: String
        let near: Coordinate?
        let limit: Int
    }

    enum Behavior: @unchecked Sendable {
        case result(Result<[PlaceSuggestion], Error>)
        case suspend
        /// Ignores task cancellation entirely and only completes when
        /// `resumeUncancellable(with:)` is called - simulates a port
        /// implementation that does not check `Task.isCancelled`, so tests
        /// can prove the model itself (not the port) is what stops a late
        /// result from corrupting state after `cancelSearch(_:)`.
        case uncancellable
    }

    private(set) var calls: [Call] = []
    private var behavior: Behavior
    /// FIFO queue, not a single slot: origin and destination searches can be
    /// in flight against this same fake simultaneously (independent tasks),
    /// so each `search(...)` call needs its own continuation preserved.
    private var pendingContinuations: [CheckedContinuation<[PlaceSuggestion], Error>] = []

    init(result: Result<[PlaceSuggestion], Error>) {
        self.behavior = .result(result)
    }

    init(behavior: Behavior) {
        self.behavior = behavior
    }

    /// Resumes the oldest still-pending call, in call order.
    func resumeUncancellable(with result: Result<[PlaceSuggestion], Error>) {
        guard !pendingContinuations.isEmpty else { return }
        pendingContinuations.removeFirst().resume(with: result)
    }

    func search(query: String, near: Coordinate?, limit: Int) async throws -> [PlaceSuggestion] {
        calls.append(Call(query: query, near: near, limit: limit))
        switch behavior {
        case let .result(result):
            return try result.get()
        case .suspend:
            try await Task.sleep(for: .seconds(60))
            throw CancellationError()
        case .uncancellable:
            return try await withCheckedThrowingContinuation { continuation in
                pendingContinuations.append(continuation)
            }
        }
    }
}
