import EVCore
import Foundation

public struct PriceObservation: Sendable, Codable, Hashable {
    public let source: ChargingDataObservation.SourceID
    public let currency: CurrencyCode
    public let energyRate: Money?
    public let sessionFee: Money?
    public let blockingFee: BlockingFeeSchedule?
    public let taxStatus: TaxStatus
    public let validFrom: Date
    public let fetchedAt: Date

    public init(
        source: ChargingDataObservation.SourceID,
        currency: CurrencyCode,
        energyRate: Money?,
        sessionFee: Money?,
        blockingFee: BlockingFeeSchedule?,
        taxStatus: TaxStatus,
        validFrom: Date,
        fetchedAt: Date
    ) {
        self.source = source
        self.currency = currency
        self.energyRate = energyRate
        self.sessionFee = sessionFee
        self.blockingFee = blockingFee
        self.taxStatus = taxStatus
        self.validFrom = validFrom
        self.fetchedAt = fetchedAt
    }
}
