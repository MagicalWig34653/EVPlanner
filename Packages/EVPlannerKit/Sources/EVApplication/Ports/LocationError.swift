/// Failures exposed by a device-location adapter.
///
/// There is deliberately no `cancelled` case: task cancellation propagates the
/// standard library's `CancellationError` directly, matching
/// ``ReverseGeocodingError``'s convention.
public enum LocationError: Error, Sendable, Equatable {
    /// The user has explicitly denied location access.
    case authorizationDenied
    /// Location access is restricted by system policy (e.g. parental controls,
    /// MDM) rather than a user choice.
    case authorizationRestricted
    /// Authorization is granted but no location could be produced.
    case locationUnavailable
    case transportFailure(String)
}
