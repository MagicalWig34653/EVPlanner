/// Controls the explanation used when country resolution returns the configured
/// global-default policy; it does not trigger another policy lookup.
public enum FallbackBehavior: Sendable, Codable, Hashable {
    case inheritGlobalDefault
    case permissive
}
