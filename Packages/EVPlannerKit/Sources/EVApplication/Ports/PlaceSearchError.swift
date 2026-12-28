/// Failures exposed by a place search adapter. There is deliberately no
/// `cancelled` case: on task cancellation an implementation propagates the
/// standard library's `CancellationError` directly rather than wrapping it.
/// This matches the untyped `throws` used here and by every repository port in
/// this directory.
public enum PlaceSearchError: Error, Sendable, Equatable {
    case invalidRequest(String)
    case noResults
    case rateLimited
    case transportFailure(String)
    case providerFailure(String)
    case invalidResponse(String)
}
