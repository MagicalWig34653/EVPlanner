import EVCore

/// The three price components that provider observations and personal tariff
/// overrides share.
public struct TariffComponents: Sendable, Codable, Hashable {
    public let energyRate: Money?
    public let sessionFee: Money?
    public let blockingFee: BlockingFeeSchedule?

    public init(energyRate: Money?, sessionFee: Money?, blockingFee: BlockingFeeSchedule?) {
        self.energyRate = energyRate
        self.sessionFee = sessionFee
        self.blockingFee = blockingFee
    }
}
