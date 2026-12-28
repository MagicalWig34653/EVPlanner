import EVCore

public enum RouteEnergyProjector {
    /// Projects SoC across already-energized route segments, interpolating
    /// net energy proportionally within the segment containing the target.
    /// Equivalent to `stateOfCharge(from: .zero, to: targetDistance, ...)`.
    public static func stateOfCharge(atDistance targetDistance: Distance, along segments: [RouteSegment], startSoC: StateOfCharge, batteryCapacity: Energy) -> StateOfCharge? {
        stateOfCharge(from: .zero, to: targetDistance, along: segments, startSoC: startSoC, batteryCapacity: batteryCapacity)
    }

    /// Projects SoC across an arbitrary along-route interval, not just from
    /// the route's absolute start. `startSoC` is the state of charge AT
    /// `fromDistance`, not at distance zero — this is what a multi-stop
    /// search needs: the SoC after charging at a previous stop, projected
    /// forward only over the remaining distance to the next candidate or
    /// the destination, never re-consuming energy for the whole 0→target
    /// span again (Codex review, Slice 8 — the single-origin-only version
    /// of this function silently produced that exact bug when reused for
    /// multi-stop transitions).
    ///
    /// Net energy consumption between two distances is independent of
    /// `startSoC` (it's a property of the route/vehicle only), so this is
    /// computed as `netEnergyConsumed(0→toDistance) - netEnergyConsumed(0→fromDistance)`
    /// rather than re-walking from `fromDistance` — both are equivalent for
    /// a route with no branching, and this form reuses one cumulative walk.
    public static func stateOfCharge(
        from fromDistance: Distance,
        to toDistance: Distance,
        along segments: [RouteSegment],
        startSoC: StateOfCharge,
        batteryCapacity: Energy
    ) -> StateOfCharge? {
        guard fromDistance >= .zero, toDistance >= fromDistance, batteryCapacity > .zero else { return nil }
        guard let energyAtFrom = netEnergyConsumed(upTo: fromDistance, along: segments),
              let energyAtTo = netEnergyConsumed(upTo: toDistance, along: segments)
        else { return nil }

        let delta = energyAtTo - energyAtFrom
        return startSoC - .fraction(of: delta, ofCapacity: batteryCapacity)
    }

    /// Cumulative net energy (consumed minus recuperated) from the route's
    /// absolute start up to `targetDistance`, interpolating proportionally
    /// within whichever segment `targetDistance` falls inside. Returns
    /// `nil` under the same conditions `stateOfCharge(atDistance:...)`
    /// always has: a negative target, a target beyond the segments' total
    /// distance, or a segment at or before the target missing its
    /// `energyEstimate` (a programming error — callers must energize
    /// segments first, never silently skipped).
    static func netEnergyConsumed(upTo targetDistance: Distance, along segments: [RouteSegment]) -> Energy? {
        guard targetDistance >= .zero else { return nil }

        var cumulative = Distance.zero
        var netEnergy = Energy.zero
        for segment in segments {
            guard let estimate = segment.energyEstimate else { return nil }
            let segmentEnd = cumulative + segment.distance
            if targetDistance <= segmentEnd {
                let fraction: Double
                if segment.distance > .zero {
                    fraction = min(max((targetDistance.meters - cumulative.meters) / segment.distance.meters, 0), 1)
                } else {
                    fraction = 0
                }
                netEnergy = netEnergy + (estimate.consumed - estimate.recuperated) * fraction
                return netEnergy
            }
            netEnergy = netEnergy + (estimate.consumed - estimate.recuperated)
            cumulative = segmentEnd
        }
        return targetDistance == cumulative ? netEnergy : nil
    }
}
