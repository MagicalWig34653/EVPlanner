import EVCore

public struct BlockingFeeSchedule: Sendable, Codable, Hashable {
    public let gracePeriod: Duration
    public let perMinuteFee: Money
    public let maximumFee: Money?

    public init(gracePeriod: Duration, perMinuteFee: Money, maximumFee: Money?) {
        self.gracePeriod = gracePeriod
        self.perMinuteFee = perMinuteFee
        self.maximumFee = maximumFee
    }
}
