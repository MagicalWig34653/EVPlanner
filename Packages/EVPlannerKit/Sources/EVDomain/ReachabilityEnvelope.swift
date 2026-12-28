import EVCore

/// The along-route distance window within which a charging stop must occur
/// to avoid violating the reserve, for a single leg starting at a given SoC
/// (docs/Architecture/05-PLANNING-PIPELINE.md, stage 4). Not yet named in
/// `03-DOMAIN-MODEL.md`'s completeness table; this is the Slice 1 design —
/// composing multiple legs into a full corridor search is Slice 4's job,
/// once `ChargingStationPort` and route segmentation exist.
public struct ReachabilityEnvelope: Sendable, Codable, Hashable {
    public enum Outcome: Sendable, Codable, Hashable {
        /// A charging stop must occur before `maxReachableDistance` to avoid
        /// violating the reserve. This is the ordinary case for any leg
        /// longer than the vehicle's range — it is not an error, and is
        /// distinct from `alreadyAtOrBelowReserve` (Codex review, Slice 1:
        /// a single `isFeasible` boolean previously conflated "you can
        /// travel a bounded distance, then must stop" with "nothing is
        /// reachable at all").
        case stopRequired
        /// Every provided segment was traversed without ever crossing the
        /// reserve; `maxReachableDistance` is the sum of all segment
        /// distances and no stop is needed within this leg.
        case allSegmentsReachable
        /// The starting SoC was already at or below the reserve — no
        /// distance can be covered without violating it.
        case alreadyAtOrBelowReserve
    }

    /// The furthest cumulative distance reachable before `outcome` applies.
    /// `.zero` when `outcome == .alreadyAtOrBelowReserve`.
    public let maxReachableDistance: Distance

    /// SoC at `maxReachableDistance`: equal to the reserve when `outcome ==
    /// .stopRequired`; the actual remaining SoC when `outcome ==
    /// .allSegmentsReachable`; the starting SoC when `outcome ==
    /// .alreadyAtOrBelowReserve`.
    public let socAtMaxReachableDistance: StateOfCharge

    public let outcome: Outcome

    public init(maxReachableDistance: Distance, socAtMaxReachableDistance: StateOfCharge, outcome: Outcome) {
        self.maxReachableDistance = maxReachableDistance
        self.socAtMaxReachableDistance = socAtMaxReachableDistance
        self.outcome = outcome
    }
}
