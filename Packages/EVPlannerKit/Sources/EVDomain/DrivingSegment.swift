import EVCore

/// A Slice-1-scoped `SegmentEnergyEstimator` input: one leg of driving at a
/// constant expected speed. The pipeline-facing `RouteSegment`
/// (docs/Architecture/03-DOMAIN-MODEL.md, "Route & Traffic") needs
/// `Polyline`, a geo primitive out of scope until Slice 4 — Slice 4 adapts a
/// `RouteSegment` into a `DrivingSegment` to reuse this estimator unchanged
/// rather than duplicating the energy math.
public struct DrivingSegment: Sendable, Codable, Hashable {
    public let distance: Distance
    public let expectedSpeed: Speed

    /// Net elevation change over the segment (positive = uphill). `nil`
    /// means no elevation data is available. Until an elevation data source
    /// is chosen (Open Decision #1,
    /// docs/Architecture/08-IMPLEMENTATION-SLICES.md), every production call
    /// site passes `nil` and the grade term is exactly zero.
    public let elevationDelta: Distance?

    /// Ambient temperature during the segment. `nil` means no reading is
    /// available and the consumption temperature modifier stays neutral.
    public let ambientTemperature: Temperature?

    public init(
        distance: Distance,
        expectedSpeed: Speed,
        elevationDelta: Distance? = nil,
        ambientTemperature: Temperature? = nil
    ) {
        self.distance = distance
        self.expectedSpeed = expectedSpeed
        self.elevationDelta = elevationDelta
        self.ambientTemperature = ambientTemperature
    }
}
