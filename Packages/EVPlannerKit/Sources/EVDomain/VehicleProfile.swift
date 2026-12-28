import EVCore

public struct VehicleProfile: Sendable, Codable, Identifiable, Hashable {
    public let id: VehicleProfileID
    public var name: String
    public var usableBatteryCapacity: Energy
    public var connectors: [ConnectorCapability]
    public var acChargeLimit: Power
    public var dcChargeLimit: Power
    public var chargingCurve: ChargingCurve
    public var energyModel: EnergyModel
    /// Never-go-below-this margin.
    public var defaultReserve: StateOfCharge

    public init(
        id: VehicleProfileID,
        name: String,
        usableBatteryCapacity: Energy,
        connectors: [ConnectorCapability],
        acChargeLimit: Power,
        dcChargeLimit: Power,
        chargingCurve: ChargingCurve,
        energyModel: EnergyModel,
        defaultReserve: StateOfCharge
    ) {
        self.id = id
        self.name = name
        self.usableBatteryCapacity = usableBatteryCapacity
        self.connectors = connectors
        self.acChargeLimit = acChargeLimit
        self.dcChargeLimit = dcChargeLimit
        self.chargingCurve = chargingCurve
        self.energyModel = energyModel
        self.defaultReserve = defaultReserve
    }
}
