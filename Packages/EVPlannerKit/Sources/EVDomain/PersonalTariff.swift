import EVCore
import Foundation

public struct PersonalTariff: Sendable, Codable, Identifiable, Hashable {
    public typealias ID = PersonalTariffID

    public let id: PersonalTariffID
    public let organization: OrganizationIdentity
    public let countryScope: ISOCountryCode?
    public let components: TariffComponents
    public let validity: DateInterval?
    /// Lower numbers are evaluated first and therefore have higher priority.
    public let priority: Int

    public init(
        id: PersonalTariffID,
        organization: OrganizationIdentity,
        countryScope: ISOCountryCode?,
        components: TariffComponents,
        validity: DateInterval?,
        priority: Int
    ) {
        self.id = id
        self.organization = organization
        self.countryScope = countryScope
        self.components = components
        self.validity = validity
        self.priority = priority
    }
}
