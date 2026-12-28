import Foundation

public struct ChargingDataObservation: Sendable, Codable, Hashable {
    public struct SourceID: Sendable, Codable, Hashable {
        public let raw: String

        public init(raw: String) {
            self.raw = raw
        }
    }

    public let source: SourceID
    public let upstreamStationID: String
    public let fetchedAt: Date
    public let freshness: Freshness
    /// A link to this observation's original provider detail page. This is
    /// `nil` only when the provider genuinely has no detail page.
    public let detailURL: URL?

    public init(
        source: SourceID,
        upstreamStationID: String,
        fetchedAt: Date,
        freshness: Freshness,
        detailURL: URL?
    ) {
        self.source = source
        self.upstreamStationID = upstreamStationID
        self.fetchedAt = fetchedAt
        self.freshness = freshness
        self.detailURL = detailURL
    }
}
