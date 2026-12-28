import EVCore

public struct ChargingCurve: Sendable, Codable, Hashable {
    /// Ordered, non-overlapping SoC segments, each with a max charge power.
    /// Deliberately data, not a formula, so real-world taper curves (which
    /// are not smooth functions) are representable and testable via
    /// fixtures (docs/Architecture/03-DOMAIN-MODEL.md).
    public struct Segment: Sendable, Codable, Hashable {
        public let socRange: ClosedRange<StateOfCharge>
        public let maxPower: Power

        public init(socRange: ClosedRange<StateOfCharge>, maxPower: Power) {
            self.socRange = socRange
            self.maxPower = maxPower
        }
    }

    /// Sorted ascending by `socRange.lowerBound` on construction, so
    /// `maxPower(at:)` resolves deterministically regardless of the order
    /// segments were authored in. Overlap/gap validity (non-overlapping,
    /// continuous 0...100 coverage) is the caller's responsibility — this
    /// type does not fail construction on a malformed curve, matching every
    /// other `EVDomain` value type's plain-initializer style; callers that
    /// need a duration across a gap get an explicit `nil` from
    /// `ChargingDurationEstimator`, not a fabricated result.
    public let segments: [Segment]

    public init(segments: [Segment]) {
        self.segments = segments.sorted { $0.socRange.lowerBound < $1.socRange.lowerBound }
    }

    /// The curve's power ceiling at `soc`. `nil` when `soc` falls outside
    /// every segment — callers must treat this as "cannot charge here", not
    /// silently fall back to a default rate.
    public func maxPower(at soc: StateOfCharge) -> Power? {
        segments.first { $0.socRange.contains(soc) }?.maxPower
    }
}
