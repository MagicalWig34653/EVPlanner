import EVCore
@testable import EVDomain

/// Two deterministic golden-fixture vehicles spanning the design space
/// (short-range/low-power vs. long-range/high-power), per
/// docs/Architecture/07-TESTING-STRATEGY.md and
/// docs/Architecture/08-IMPLEMENTATION-SLICES.md. Values are chosen to be
/// exact at the curve/point boundaries so tests can hand-verify results
/// without interpolation rounding.
enum ReferenceVehicles {
    /// Short-range, low-power compact EV.
    static let compact = VehicleProfile(
        id: VehicleProfileID(),
        name: "Reference Compact",
        usableBatteryCapacity: .kilowattHours(40),
        connectors: [ConnectorCapability(connectorType: .ccs, maxPower: .kilowatts(50))],
        acChargeLimit: .kilowatts(7.4),
        dcChargeLimit: .kilowatts(50),
        chargingCurve: ChargingCurve(segments: [
            .init(socRange: StateOfCharge(percentage: 0)...StateOfCharge(percentage: 50), maxPower: .kilowatts(50)),
            .init(socRange: StateOfCharge(percentage: 50)...StateOfCharge(percentage: 80), maxPower: .kilowatts(30)),
            .init(socRange: StateOfCharge(percentage: 80)...StateOfCharge(percentage: 100), maxPower: .kilowatts(15)),
        ]),
        energyModel: EnergyModel(
            consumptionBySpeed: [
                SpeedConsumptionPoint(speed: .kilometersPerHour(50), consumptionRate: EnergyRate(wattHoursPerKilometer: 120)),
                SpeedConsumptionPoint(speed: .kilometersPerHour(120), consumptionRate: EnergyRate(wattHoursPerKilometer: 200)),
            ],
            temperatureModifier: TemperatureModifierCurve(points: [
                .init(temperature: .init(celsius: -10), multiplier: 1.3),
                .init(temperature: .init(celsius: 20), multiplier: 1.0),
                .init(temperature: .init(celsius: 35), multiplier: 1.05),
            ]),
            auxiliaryLoad: .kilowatts(0.8),
            elevationEnergyPerMeterRise: Energy(wattHours: 2.0),
            regenerativeBrakingLimit: .kilowatts(30)
        ),
        defaultReserve: StateOfCharge(percentage: 10)
    )

    /// Long-range, high-power flagship EV.
    static let flagship = VehicleProfile(
        id: VehicleProfileID(),
        name: "Reference Flagship",
        usableBatteryCapacity: .kilowattHours(100),
        connectors: [ConnectorCapability(connectorType: .ccs, maxPower: .kilowatts(250))],
        acChargeLimit: .kilowatts(11),
        dcChargeLimit: .kilowatts(250),
        chargingCurve: ChargingCurve(segments: [
            .init(socRange: StateOfCharge(percentage: 0)...StateOfCharge(percentage: 50), maxPower: .kilowatts(250)),
            .init(socRange: StateOfCharge(percentage: 50)...StateOfCharge(percentage: 80), maxPower: .kilowatts(150)),
            .init(socRange: StateOfCharge(percentage: 80)...StateOfCharge(percentage: 100), maxPower: .kilowatts(60)),
        ]),
        energyModel: EnergyModel(
            consumptionBySpeed: [
                SpeedConsumptionPoint(speed: .kilometersPerHour(50), consumptionRate: EnergyRate(wattHoursPerKilometer: 140)),
                SpeedConsumptionPoint(speed: .kilometersPerHour(120), consumptionRate: EnergyRate(wattHoursPerKilometer: 220)),
            ],
            temperatureModifier: TemperatureModifierCurve(points: [
                .init(temperature: .init(celsius: -10), multiplier: 1.25),
                .init(temperature: .init(celsius: 20), multiplier: 1.0),
                .init(temperature: .init(celsius: 35), multiplier: 1.04),
            ]),
            auxiliaryLoad: .kilowatts(1.0),
            elevationEnergyPerMeterRise: Energy(wattHours: 3.0),
            regenerativeBrakingLimit: .kilowatts(80)
        ),
        defaultReserve: StateOfCharge(percentage: 10)
    )
}
