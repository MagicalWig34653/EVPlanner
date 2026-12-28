import EVCore

/// Speed-dependent consumption curve plus modifiers. Kept as data points +
/// interpolation, not a single formula, because manufacturer consumption
/// curves are non-linear (docs/Architecture/03-DOMAIN-MODEL.md).
public struct EnergyModel: Sendable, Codable, Hashable {
    public let consumptionBySpeed: [SpeedConsumptionPoint]
    public let temperatureModifier: TemperatureModifierCurve
    /// Climate, electronics baseline — drawn continuously over a segment's duration.
    public let auxiliaryLoad: Power

    /// Consumption (uphill) / recuperation (downhill) per meter of net
    /// elevation change. A single data-driven rate rather than full
    /// vehicle-mass physics, to stay consistent with this model's
    /// curve-based philosophy (`03-DOMAIN-MODEL.md`'s stated rationale for
    /// `consumptionBySpeed`). Real elevation data does not exist yet (Open
    /// Decision #1, `docs/Architecture/08-IMPLEMENTATION-SLICES.md`); every
    /// Slice 1 production call site passes `DrivingSegment.elevationDelta =
    /// nil`, so this field's math is exercised only by tests until an
    /// elevation data source is chosen.
    public let elevationEnergyPerMeterRise: Energy

    /// Caps recuperated energy regardless of how steep a negative grade is
    /// (docs/Architecture/05-PLANNING-PIPELINE.md, stage 3).
    public let regenerativeBrakingLimit: Power

    public init(
        consumptionBySpeed: [SpeedConsumptionPoint],
        temperatureModifier: TemperatureModifierCurve,
        auxiliaryLoad: Power,
        elevationEnergyPerMeterRise: Energy,
        regenerativeBrakingLimit: Power
    ) {
        self.consumptionBySpeed = consumptionBySpeed
        self.temperatureModifier = temperatureModifier
        self.auxiliaryLoad = auxiliaryLoad
        self.elevationEnergyPerMeterRise = elevationEnergyPerMeterRise
        self.regenerativeBrakingLimit = regenerativeBrakingLimit
    }
}
