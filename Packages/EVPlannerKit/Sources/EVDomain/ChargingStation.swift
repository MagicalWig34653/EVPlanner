import EVCore

public struct ChargingStation: Sendable, Codable, Hashable, Identifiable {
    public let id: ChargingSiteID
    public let coordinate: Coordinate
    public let operatorIdentity: OrganizationIdentity
    public let mobilityProviders: [OrganizationIdentity]
    public let connectors: [ConnectorCapability]
    public let accessRestriction: AccessRestriction?
    public let openingHours: OpeningHours?
    public let observations: [ChargingDataObservation]
    public let identity: ChargingSiteIdentity
    /// Country as stated by the data provider; `nil` when it states none.
    public let country: ISOCountryCode?

    public init(
        id: ChargingSiteID,
        coordinate: Coordinate,
        operatorIdentity: OrganizationIdentity,
        mobilityProviders: [OrganizationIdentity] = [],
        connectors: [ConnectorCapability],
        accessRestriction: AccessRestriction? = nil,
        openingHours: OpeningHours? = nil,
        observations: [ChargingDataObservation],
        identity: ChargingSiteIdentity,
        country: ISOCountryCode? = nil
    ) {
        self.id = id
        self.coordinate = coordinate
        self.operatorIdentity = operatorIdentity
        self.mobilityProviders = mobilityProviders
        self.connectors = connectors
        self.accessRestriction = accessRestriction
        self.openingHours = openingHours
        self.observations = observations
        self.identity = identity
        self.country = country
    }
}
