/// An ISO 4217 currency code supplied by an adapter, mapper, or user setting.
public struct CurrencyCode: Sendable, Codable, Hashable {
    public let raw: String

    public init(raw: String) {
        self.raw = raw
    }
}
