/// Errors common to every repository port in this module. Adapter-specific
/// failures (e.g. a decoding error inside `EVPersistence`) are wrapped into one
/// of these cases at the adapter boundary rather than leaking the adapter's own
/// error type across the port (`01-MODULES.md`: ports are the only abstraction a
/// feature/use-case layer depends on).
public enum RepositoryError: Error, Sendable, Equatable {
    case notFound
    case invalidRecord(String)
}
