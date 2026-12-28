import EVCore

public struct ChargingStopCandidate: Sendable, Codable, Hashable {
    public let station: ChargingStation
    public let arrivalSoC: StateOfCharge
    public let feasible: Bool
    public let detour: Distance

    public init(station: ChargingStation, arrivalSoC: StateOfCharge, feasible: Bool, detour: Distance) {
        self.station = station
        self.arrivalSoC = arrivalSoC
        self.feasible = feasible
        self.detour = detour
    }
}
