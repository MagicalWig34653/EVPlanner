import Foundation

/// Thin `UUID` wrapper so a `VehicleProfileID` can never be swapped for
/// another aggregate's id at a call site (`docs/Architecture/01-MODULES.md`).
public struct VehicleProfileID: Sendable, Codable, Hashable, RawRepresentable {
    public let rawValue: UUID

    public init(rawValue: UUID) {
        self.rawValue = rawValue
    }

    public init() {
        self.rawValue = UUID()
    }
}
