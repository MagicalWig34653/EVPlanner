import Foundation

/// Thin `UUID` wrapper preventing a personal tariff id from being swapped with
/// another aggregate's id at a call site.
public struct PersonalTariffID: Sendable, Codable, Hashable, RawRepresentable {
    public let rawValue: UUID

    public init(rawValue: UUID) {
        self.rawValue = rawValue
    }

    public init() {
        self.rawValue = UUID()
    }
}
