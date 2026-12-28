import EVCore
import Foundation

public enum RouteSegmentizer {
    public static let defaultSamplingInterval = Distance.kilometers(1)

    /// Subdivides provider route steps into uniformly paced route segments.
    ///
    /// With uniform speed and no elevation, subdivision does not change total
    /// energy: energy is linear in distance at a fixed speed. The sampling
    /// interval is forward-looking support for elevation, corridor tiling, and
    /// navigation-progress mapping, not Slice-4 numerical precision.
    public static func segments(
        for route: RouteSkeleton,
        samplingInterval: Distance = defaultSamplingInterval
    ) -> [RouteSegment] {
        guard route.totalDistance > .zero,
              route.expectedTravelTime > .zero,
              route.polyline.coordinates.count >= 2 else {
            return []
        }

        let speed = Speed(
            metersPerSecond: route.totalDistance.meters / route.expectedTravelTime.seconds
        )
        let usableSteps = route.steps.filter {
            $0.distance > .zero && $0.polyline.coordinates.count >= 2
        }
        let steps = usableSteps.isEmpty
            ? [RouteSkeleton.Step(polyline: route.polyline, distance: route.totalDistance)]
            : usableSteps

        return steps.flatMap { step in
            let requestedPieceCount: Int
            if samplingInterval > .zero, samplingInterval.meters.isFinite {
                // A finite-but-tiny samplingInterval relative to step.distance
                // (or a crafted/malformed step) can push the raw ratio far
                // beyond Int's representable range, where a bare
                // `Int(ceil(...))` traps — a Codex review found this on a
                // sibling call site. Clamping the ceil'd Double before
                // converting keeps this pure function non-throwing for any
                // finite input, and doubles as a resource-exhaustion guard
                // (nothing legitimate needs a route step split into more
                // than a million pieces).
                let rawPieceCount = (step.distance.meters / samplingInterval.meters).rounded(.up)
                let maxPieceCount = 1_000_000.0
                requestedPieceCount = rawPieceCount.isFinite
                    ? Int(min(max(rawPieceCount, 1), maxPieceCount))
                    : Int(maxPieceCount)
            } else {
                requestedPieceCount = 1
            }

            let stepGeometricLength = step.polyline.geometricLength
            let splitInterval = stepGeometricLength * (1 / Double(requestedPieceCount))
            let pieces = step.polyline.split(everyGeometricDistance: splitInterval)

            return pieces.map { piece in
                let segmentDistance: Distance
                if stepGeometricLength > .zero {
                    segmentDistance = step.distance
                        * (piece.geometricLength.meters / stepGeometricLength.meters)
                } else {
                    segmentDistance = step.distance * (1 / Double(pieces.count))
                }

                return RouteSegment(
                    polyline: piece,
                    distance: segmentDistance,
                    expectedSpeed: speed
                )
            }
        }
    }
}
