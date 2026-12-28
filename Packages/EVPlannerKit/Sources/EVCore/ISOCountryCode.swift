/// An ISO 3166-1 alpha-2 country code supplied by an adapter or mapper.
public struct ISOCountryCode: Sendable, Codable, Hashable {
    public let raw: String

    public init(raw: String) {
        self.raw = raw
    }
}
