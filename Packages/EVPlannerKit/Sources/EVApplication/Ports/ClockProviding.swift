import Foundation

/// The one seam production code uses to read "now." Tests inject a mutable
/// fake clock so every TTL/expiry boundary test is deterministic instead of
/// depending on wall-clock timing.
public protocol ClockProviding: Sendable {
    var now: Date { get }
}
