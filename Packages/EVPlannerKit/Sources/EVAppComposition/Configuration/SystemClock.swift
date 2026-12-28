import EVApplication
import Foundation

/// The production `ClockProviding` — wall-clock time. Tests use a fake
/// clock instead, so every TTL/expiry boundary stays deterministic.
public struct SystemClock: ClockProviding {
    public init() {}

    public var now: Date { Date() }
}
