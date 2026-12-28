public enum ChargingStationError: Error, Sendable, Equatable {
    case missingAPIKey
    /// A caller-supplied coordinate or radius is invalid (non-finite, an
    /// out-of-range latitude/longitude, or a non-positive/non-finite
    /// radius). Rejected before any network request is attempted.
    case invalidRequest(String)
    case rateLimited
    case transportFailure(String)
    case providerFailure(String)
    case malformedResponse(String)
    /// A per-request denial, such as an unrelated 403. Per ADR-0019 section 7,
    /// a bare 401 or 403 is not evidence of global credential revocation and
    /// must not be conflated with a confirmed provider revocation signature.
    case credentialRejected(String)
    /// The shared API key is confirmed, using the provider-documented
    /// signature, as revoked or rotated. This distinction deliberately limits
    /// a full cache wipe to a classified, global credential revocation.
    case credentialRevoked
}
