/// Failures exposed by a directions adapter. There is deliberately no
/// `cancelled` case: on task cancellation an implementation propagates the
/// standard library's `CancellationError` directly rather than wrapping it.
/// This matches the untyped `throws` used here and by every repository port in
/// this directory.
public enum DirectionsError: Error, Sendable, Equatable {
    case noRouteFound
    case locationNotRoutable
    case rateLimited
    case transportFailure(String)
    case providerFailure(String)
    case invalidRequest(String)
    case invalidResponse(String)
}
