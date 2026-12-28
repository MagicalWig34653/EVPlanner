import EVCore
import Foundation

/// What a driver knows and types in about their own car. Everything else a
/// `VehicleProfile` needs is derived from these values and the reference
/// vehicle's curve shapes.
public struct VehicleSpecification: Sendable, Equatable {
    public static let batteryRange = 1.0...250.0 // kWh
    public static let consumptionRange = 5.0...60.0 // kWh per 100 km
    public static let powerRange = 1.0...1000.0 // kW

    /// The driving speed at which the entered consumption applies; also a
    /// point of the reference consumption curve.
    static let consumptionSpeed = Speed.kilometersPerHour(90)

    public var name: String
    public var usableBatteryCapacity: Energy
    public var consumption: EnergyRate
    public var dcChargeLimit: Power
    public var acChargeLimit: Power
    public var connectors: Set<ConnectorType>

    public init(
        name: String,
        usableBatteryCapacity: Energy,
        consumption: EnergyRate,
        dcChargeLimit: Power,
        acChargeLimit: Power,
        connectors: Set<ConnectorType>
    ) {
        self.name = name
        self.usableBatteryCapacity = usableBatteryCapacity
        self.consumption = consumption
        self.dcChargeLimit = dcChargeLimit
        self.acChargeLimit = acChargeLimit
        self.connectors = connectors
    }

    public var hasDCConnector: Bool { connectors.contains { $0 != .type2 } }
    public var hasACConnector: Bool { connectors.contains(.type2) }

    public var isValid: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && Self.batteryRange.contains(usableBatteryCapacity.kilowattHours)
            && Self.consumptionRange.contains(consumption.wattHoursPerKilometer / 10)
            && !connectors.isEmpty
            && (!hasDCConnector || Self.powerRange.contains(dcChargeLimit.kilowatts))
            && (!hasACConnector || Self.powerRange.contains(acChargeLimit.kilowatts))
    }
}

public extension VehicleProfile {
    init(id: VehicleProfileID, specification: VehicleSpecification, defaultReserve: StateOfCharge? = nil) {
        let template = ReferenceVehicleCatalog.defaultProfile(id: id)
        let model = template.energyModel
        let speed = VehicleSpecification.consumptionSpeed
        // The auxiliary load is added on top per driving time, so it is taken
        // out of the entered consumption before scaling the speed curve.
        let auxiliaryRate = model.auxiliaryLoad.watts / speed.kilometersPerHour
        let scale = (specification.consumption.wattHoursPerKilometer - auxiliaryRate)
            / model.consumptionBySpeed.interpolatedRate(at: speed).wattHoursPerKilometer

        // Without a fast-charging plug the car never charges faster than AC.
        let acLimit = specification.hasACConnector ? specification.acChargeLimit : specification.dcChargeLimit
        let dcLimit = specification.hasDCConnector ? specification.dcChargeLimit : specification.acChargeLimit
        let order: [ConnectorType] = [.ccs, .type2, .chademo, .nacs]

        self.init(
            id: id,
            name: specification.name.trimmingCharacters(in: .whitespacesAndNewlines),
            usableBatteryCapacity: specification.usableBatteryCapacity,
            connectors: order.filter(specification.connectors.contains).map {
                ConnectorCapability(connectorType: $0, maxPower: $0 == .type2 ? acLimit : dcLimit)
            },
            acChargeLimit: acLimit,
            dcChargeLimit: dcLimit,
            chargingCurve: ChargingCurve(segments: [(0.0, 50.0, 1.0), (50, 80, 0.72), (80, 100, 0.28)].map { lower, upper, share in
                .init(
                    socRange: StateOfCharge(percentage: lower)...StateOfCharge(percentage: upper),
                    maxPower: Power(watts: dcLimit.watts * share)
                )
            }),
            energyModel: EnergyModel(
                consumptionBySpeed: model.consumptionBySpeed.map {
                    SpeedConsumptionPoint(speed: $0.speed, consumptionRate: EnergyRate(wattHoursPerKilometer: $0.consumptionRate.wattHoursPerKilometer * scale))
                },
                temperatureModifier: model.temperatureModifier,
                auxiliaryLoad: model.auxiliaryLoad,
                elevationEnergyPerMeterRise: model.elevationEnergyPerMeterRise,
                regenerativeBrakingLimit: model.regenerativeBrakingLimit
            ),
            defaultReserve: defaultReserve ?? template.defaultReserve
        )
    }

    var specification: VehicleSpecification {
        let speed = VehicleSpecification.consumptionSpeed
        let auxiliaryRate = energyModel.auxiliaryLoad.watts / speed.kilometersPerHour
        return VehicleSpecification(
            name: name,
            usableBatteryCapacity: usableBatteryCapacity,
            consumption: EnergyRate(wattHoursPerKilometer: energyModel.consumptionBySpeed.interpolatedRate(at: speed).wattHoursPerKilometer + auxiliaryRate),
            dcChargeLimit: dcChargeLimit,
            acChargeLimit: acChargeLimit,
            connectors: Set(connectors.map(\.connectorType))
        )
    }
}
