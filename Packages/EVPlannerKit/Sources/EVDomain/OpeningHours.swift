public struct OpeningHours: Sendable, Codable, Hashable {
    public struct DayInterval: Sendable, Codable, Hashable {
        /// The weekday using Foundation's `Calendar.Component.weekday`
        /// convention: 1 is Sunday and 7 is Saturday.
        public let weekday: Int
        /// Minutes since midnight in the charging site's local time.
        public let opensAtMinute: Int
        /// Minutes since midnight in the charging site's local time.
        public let closesAtMinute: Int

        public init(weekday: Int, opensAtMinute: Int, closesAtMinute: Int) {
            self.weekday = weekday
            self.opensAtMinute = opensAtMinute
            self.closesAtMinute = closesAtMinute
        }
    }

    public enum Availability: Sendable, Codable, Hashable {
        case alwaysOpen
        case weekly([DayInterval])
        case unknown
    }

    public let availability: Availability
    public let rawDescription: String?

    public init(availability: Availability, rawDescription: String? = nil) {
        self.availability = availability
        self.rawDescription = rawDescription
    }
}
