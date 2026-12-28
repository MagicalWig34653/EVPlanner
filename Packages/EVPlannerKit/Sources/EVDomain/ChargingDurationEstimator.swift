import EVCore

/// Stage 8 of the planning pipeline (docs/Architecture/05-PLANNING-PIPELINE.md):
/// integrates power over `ChargingCurve` segments across the requested SoC
/// window, honoring both the vehicle's charge limit and the station's power
/// limit, rather than assuming a constant rate — realistic near the 80–100%
/// taper. `nil` means the estimate cannot be made (invalid SoC window,
/// non-positive capacity/power, or the curve does not continuously cover the
/// requested window — including a gap narrower than a sampling step, which a
/// fixed-step numeric integration could silently skip) — never a silently
/// fabricated duration.
///
/// Integrates exactly per curve segment (the curve is piecewise-constant
/// power, per `ChargingCurve`'s own documentation) rather than numerically
/// sampling at fixed steps: a Codex review of the original 1000-step
/// midpoint-sampling version found it could miss a curve gap or an
/// uncovered endpoint that fell between sample points.
public enum ChargingDurationEstimator {
    public static func duration(
        from arrivalSoC: StateOfCharge,
        to departureSoC: StateOfCharge,
        batteryCapacity: Energy,
        curve: ChargingCurve,
        vehicleChargeLimit: Power,
        stationPowerLimit: Power
    ) -> Duration? {
        guard departureSoC >= arrivalSoC else { return nil }
        guard departureSoC > arrivalSoC else { return .zero }
        guard batteryCapacity > .zero else { return nil }

        let effectiveLimit = min(vehicleChargeLimit, stationPowerLimit)
        guard effectiveLimit > .zero else { return nil }

        // Ascending by lower bound so the window can be walked left to
        // right and any gap against `cursor` is detected deterministically,
        // regardless of how the curve's segments were authored/ordered.
        let sortedSegments = curve.segments.sorted { $0.socRange.lowerBound < $1.socRange.lowerBound }

        var elapsed = Duration.zero
        var cursor = arrivalSoC

        for segment in sortedSegments {
            guard cursor < departureSoC else { break }
            guard segment.socRange.upperBound > cursor else { continue }
            guard segment.socRange.lowerBound <= cursor else {
                return nil // a gap exists between `cursor` and this segment's start
            }

            let segmentEnd = min(segment.socRange.upperBound, departureSoC)
            let span = segmentEnd.percentage - cursor.percentage
            guard span > 0 else { continue }

            let stepPower = min(segment.maxPower, effectiveLimit)
            guard stepPower > .zero else { return nil }

            let energy = Energy.corresponding(to: StateOfCharge(percentage: span), ofCapacity: batteryCapacity)
            elapsed += .seconds(energy.wattHours / stepPower.watts * 3600)
            cursor = segmentEnd
        }

        guard cursor >= departureSoC else { return nil } // curve does not reach departureSoC
        return elapsed
    }
}
