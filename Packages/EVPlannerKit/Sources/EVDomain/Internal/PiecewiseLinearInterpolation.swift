/// Piecewise-linear interpolation over ordered (x, y) points. A query outside
/// the point range clamps to the nearest endpoint's y rather than
/// extrapolating — these curves represent measured/published data, not a
/// formula valid beyond its measured domain.
enum PiecewiseLinearInterpolation {
    static func interpolate(x: Double, points: [(x: Double, y: Double)]) -> Double {
        guard !points.isEmpty else { return 0 }
        let sorted = points.sorted { $0.x < $1.x }
        if x <= sorted[0].x { return sorted[0].y }
        if x >= sorted[sorted.count - 1].x { return sorted[sorted.count - 1].y }
        for index in 1..<sorted.count {
            let lower = sorted[index - 1]
            let upper = sorted[index]
            guard x <= upper.x else { continue }
            guard upper.x != lower.x else { return lower.y }
            let t = (x - lower.x) / (upper.x - lower.x)
            return lower.y + t * (upper.y - lower.y)
        }
        return sorted[sorted.count - 1].y
    }
}
