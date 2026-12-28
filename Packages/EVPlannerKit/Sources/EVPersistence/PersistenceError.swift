import Foundation

/// Errors raised while mapping between `EVDomain` value types and this
/// module's `@Model` record types (ADR-0004). Never surfaced past
/// `EVPersistence`'s repository conformances without being wrapped into an
/// `EVApplication.RepositoryError` at the port boundary.
public enum PersistenceError: Error, Sendable, Equatable {
    /// A record's `schemaVersion` column names a version this build's payload
    /// decoder has no case for (ADR-0007's dispatch switch has a `default`
    /// that throws this rather than silently misreading newer/older data as
    /// the current shape).
    case unknownSchemaVersion(Int)
    case encodingFailed(String)
    case decodingFailed(String)
    /// A record was read back with a foreign-key or raw-value column that
    /// cannot map to any valid domain value (e.g. a `statusRaw` string that
    /// isn't one of `TripPlan.Status`'s raw values) — a corruption signal,
    /// never silently coerced to a default.
    case invalidRecord(String)
}
