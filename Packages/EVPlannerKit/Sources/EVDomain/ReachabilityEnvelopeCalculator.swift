import EVCore

/// Stage 4 of the planning pipeline (docs/Architecture/05-PLANNING-PIPELINE.md):
/// walks a leg's segments, accumulating energy via `SegmentEnergyEstimator`,
/// and finds the exact along-route distance at which SoC would cross the
/// reserve — never letting the reported SoC go below the reserve, and never
/// silently clamping instead of reporting infeasibility
/// (docs/Architecture/07-TESTING-STRATEGY.md).
public enum ReachabilityEnvelopeCalculator {
    public static func envelope(
        for segments: [DrivingSegment],
        vehicle: VehicleProfile,
        startSoC: StateOfCharge,
        reserve: StateOfCharge
    ) -> ReachabilityEnvelope {
        guard startSoC > reserve else {
            return ReachabilityEnvelope(maxReachableDistance: .zero, socAtMaxReachableDistance: startSoC, outcome: .alreadyAtOrBelowReserve)
        }

        var cumulativeDistance = Distance.zero
        var currentSoC = startSoC

        for segment in segments {
            let estimate = SegmentEnergyEstimator.estimate(segment, vehicle: vehicle)
            let netConsumed = estimate.consumed - estimate.recuperated
            let socDelta = StateOfCharge.fraction(of: netConsumed, ofCapacity: vehicle.usableBatteryCapacity)
            let socAfterSegment = currentSoC - socDelta

            if socAfterSegment <= reserve {
                // The reserve is crossed partway through this segment —
                // interpolate the exact distance rather than reporting the
                // whole segment as reachable (or none of it).
                let socSpan = currentSoC.percentage - socAfterSegment.percentage
                let fraction = socSpan > 0 ? (currentSoC.percentage - reserve.percentage) / socSpan : 0
                let distanceIntoSegment = segment.distance * max(0, min(1, fraction))
                return ReachabilityEnvelope(
                    maxReachableDistance: cumulativeDistance + distanceIntoSegment,
                    socAtMaxReachableDistance: reserve,
                    outcome: .stopRequired
                )
            }

            cumulativeDistance = cumulativeDistance + segment.distance
            currentSoC = socAfterSegment
        }

        // The reserve was never crossed within the given segments — every
        // segment is reachable; report the endpoint actually reached.
        return ReachabilityEnvelope(maxReachableDistance: cumulativeDistance, socAtMaxReachableDistance: currentSoC, outcome: .allSegmentsReachable)
    }
}
