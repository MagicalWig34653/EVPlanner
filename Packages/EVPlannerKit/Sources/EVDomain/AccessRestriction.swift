public enum AccessRestriction: Sendable, Codable, Hashable {
    case publicAccess
    case customersOnly(note: String?)
    case restricted(note: String?)
    case unknown
}
