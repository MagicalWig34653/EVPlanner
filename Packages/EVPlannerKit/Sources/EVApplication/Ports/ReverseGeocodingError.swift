/// Failures exposed by a reverse-geocoding adapter.
///
/// There is deliberately no `cancelled` case: task cancellation propagates the
/// standard library's `CancellationError` directly. `rateLimited` is retained
/// for symmetry and forward compatibility with providers, although Core
/// Location currently documents no distinct rate-limit error signal.
public enum ReverseGeocodingError: Error, Sendable, Equatable {
    case invalidRequest(String)
    /// The provider completed without producing any placemark.
    ///
    /// This differs from a successful `nil` country code: in that case a
    /// placemark exists but carries no country information.
    case noResult
    case rateLimited
    case transportFailure(String)
    case providerFailure(String)
}
