import EVApplication
import EVDomain

actor FakeDirectionsPort: DirectionsPort {
    enum Behavior: @unchecked Sendable {
        case result(Result<[RouteCandidate], Error>)
        case suspend
        /// Ignores task cancellation entirely and only completes when
        /// `resumeUncancellable(with:)` is called - see
        /// `FakePlaceSearchPort.Behavior.uncancellable`'s identical reasoning.
        case uncancellable
    }

    private(set) var calls: [RouteRequest] = []
    private var behavior: Behavior
    private var pendingContinuations: [CheckedContinuation<[RouteCandidate], Error>] = []

    init(result: Result<[RouteCandidate], Error>) {
        self.behavior = .result(result)
    }

    init(behavior: Behavior) {
        self.behavior = behavior
    }

    func setBehavior(_ behavior: Behavior) {
        self.behavior = behavior
    }

    func resumeUncancellable(with result: Result<[RouteCandidate], Error>) {
        guard !pendingContinuations.isEmpty else { return }
        pendingContinuations.removeFirst().resume(with: result)
    }

    func route(for request: RouteRequest) async throws -> [RouteCandidate] {
        calls.append(request)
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
