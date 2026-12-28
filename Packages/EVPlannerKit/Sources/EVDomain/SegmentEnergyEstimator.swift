import EVCore

/// Stage 3 of the planning pipeline (docs/Architecture/05-PLANNING-PIPELINE.md):
/// per-segment energy consumption from the speed-dependent consumption
/// curve, temperature modifier, and auxiliary load, plus a data-driven
/// elevation term capped at the vehicle's regen limit. Pure function, no I/O.
public enum SegmentEnergyEstimator {
    public static func estimate(_ segment: DrivingSegment, vehicle: VehicleProfile) -> EnergyEstimate {
        let baseRate = vehicle.energyModel.consumptionBySpeed.interpolatedRate(at: segment.expectedSpeed)
        let temperatureMultiplier = vehicle.energyModel.temperatureModifier.interpolatedMultiplier(at: segment.ambientTemperature)
        let drivingEnergy = (baseRate * segment.distance) * temperatureMultiplier

        let duration = segment.expectedSpeed.duration(toCover: segment.distance) ?? .zero
        let auxiliaryEnergy = vehicle.energyModel.auxiliaryLoad.energy(over: duration)

        var gradeConsumed = Energy.zero
        var recuperated = Energy.zero

        if let elevationDelta = segment.elevationDelta {
            if elevationDelta.meters > 0 {
                gradeConsumed = vehicle.energyModel.elevationEnergyPerMeterRise * elevationDelta.meters
            } else if elevationDelta.meters < 0 {
                let rawRecuperation = vehicle.energyModel.elevationEnergyPerMeterRise * (-elevationDelta.meters)
                let regenCap = vehicle.energyModel.regenerativeBrakingLimit.energy(over: duration)
                recuperated = min(rawRecuperation, regenCap)
            }
        } else {
            // No elevation data source is chosen yet (Open Decision #1,
            // docs/Architecture/08-IMPLEMENTATION-SLICES.md) — every
            // production call site passes `elevationDelta: nil`, so the
            // grade term is exactly zero and that assumption is stated
            // explicitly rather than silently treated as flat terrain.
        }

        var confidenceNotes: [String] = []
        if segment.elevationDelta == nil {
            confidenceNotes.append("no elevation data")
        }
        if segment.ambientTemperature == nil {
            confidenceNotes.append("no ambient temperature data")
        }
        let confidenceNote = confidenceNotes.isEmpty
            ? nil
            : confidenceNotes.joined(separator: "; ")

        let consumed = drivingEnergy + auxiliaryEnergy + gradeConsumed
        return EnergyEstimate(consumed: consumed, recuperated: recuperated, confidenceNote: confidenceNote)
    }
}
