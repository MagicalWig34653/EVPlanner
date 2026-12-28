import EVCore

/// A selected charging stop with the price evidence frozen at planning time.
public struct ChargingStopPlan: Sendable, Codable, Identifiable, Hashable {
    public let id: ChargingStopID
    public let station: ChargingStation
    public let arrivalSoC: StateOfCharge
    public let departureSoC: StateOfCharge
    public let estimatedDuration: Duration
    public let effectivePrice: EffectivePrice
    public let reasonSelected: PlanExplanation.Fact
    public let alternatives: [ChargingStopCandidate]

    public init(id: ChargingStopID, station: ChargingStation, arrivalSoC: StateOfCharge, departureSoC: StateOfCharge, estimatedDuration: Duration, effectivePrice: EffectivePrice, reasonSelected: PlanExplanation.Fact, alternatives: [ChargingStopCandidate]) {
        self.id = id
        self.station = station
        self.arrivalSoC = arrivalSoC
        self.departureSoC = departureSoC
        self.estimatedDuration = estimatedDuration
        self.effectivePrice = effectivePrice
        self.reasonSelected = reasonSelected
        self.alternatives = alternatives
    }
}
