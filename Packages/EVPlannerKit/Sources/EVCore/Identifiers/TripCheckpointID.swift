import Foundation

/// Identifies a `TripCheckpoint` — the synced, coarse-grained projection of an
/// `ActiveTrip`'s state written at every transition (`04-PERSISTENCE-AND-SYNC.md`).
public struct TripCheckpointID: Sendable, Codable, Hashable, RawRepresentable {
    public let rawValue: UUID

    public init(rawValue: UUID) {
        self.rawValue = rawValue
    }

    public init() {
        self.rawValue = UUID()
    }
}
