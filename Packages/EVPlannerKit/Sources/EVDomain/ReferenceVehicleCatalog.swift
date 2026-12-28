import EVCore

public enum ReferenceVehicleCatalog {
    public static func defaultProfile(id: VehicleProfileID) -> VehicleProfile {
        VehicleProfile(
            id: id,
            name: "Reference Compact EV",
            usableBatteryCapacity: .kilowattHours(58),
            connectors: [
                ConnectorCapability(connectorType: .type2, maxPower: .kilowatts(11)),
                ConnectorCapability(connectorType: .ccs, maxPower: .kilowatts(125)),
            ],
            acChargeLimit: .kilowatts(11),
            dcChargeLimit: .kilowatts(125),
            chargingCurve: ChargingCurve(segments: [
                .init(socRange: StateOfCharge(percentage: 0)...StateOfCharge(percentage: 50), maxPower: .kilowatts(125)),
                .init(socRange: StateOfCharge(percentage: 50)...StateOfCharge(percentage: 80), maxPower: .kilowatts(90)),
                .init(socRange: StateOfCharge(percentage: 80)...StateOfCharge(percentage: 100), maxPower: .kilowatts(35)),
            ]),
            energyModel: EnergyModel(
                consumptionBySpeed: [
                    SpeedConsumptionPoint(speed: .kilometersPerHour(30), consumptionRate: EnergyRate(wattHoursPerKilometer: 125)),
                    SpeedConsumptionPoint(speed: .kilometersPerHour(50), consumptionRate: EnergyRate(wattHoursPerKilometer: 135)),
                    SpeedConsumptionPoint(speed: .kilometersPerHour(90), consumptionRate: EnergyRate(wattHoursPerKilometer: 165)),
                    SpeedConsumptionPoint(speed: .kilometersPerHour(120), consumptionRate: EnergyRate(wattHoursPerKilometer: 205)),
                    SpeedConsumptionPoint(speed: .kilometersPerHour(130), consumptionRate: EnergyRate(wattHoursPerKilometer: 220)),
                ],
                temperatureModifier: TemperatureModifierCurve(points: [
                    .init(temperature: .init(celsius: -10), multiplier: 1.30),
                    .init(temperature: .init(celsius: 0), multiplier: 1.18),
                    .init(temperature: .init(celsius: 20), multiplier: 1.00),
                    .init(temperature: .init(celsius: 35), multiplier: 1.05),
                ]),
                auxiliaryLoad: .kilowatts(0.7),
                elevationEnergyPerMeterRise: Energy(wattHours: 2.2),
                regenerativeBrakingLimit: .kilowatts(50)
            ),
            defaultReserve: StateOfCharge(percentage: 10)
        )
    }
}
