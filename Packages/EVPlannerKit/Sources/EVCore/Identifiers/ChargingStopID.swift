import Foundation

/// Identifies a planned charging stop. Introduced in Slice 2 because
/// `ActiveTrip.State.approachingCharger`/`.charging` need to reference
/// *which* stop without depending on the full `ChargingStopPlan` type
/// (Slice 7+, needs `ChargingStation`/geo primitives out of scope here).
public struct ChargingStopID: Sendable, Codable, Hashable, RawRepresentable {
    public let rawValue: UUID

    public init(rawValue: UUID) {
        self.rawValue = rawValue
    }

    public init() {
        self.rawValue = UUID()
    }
}
