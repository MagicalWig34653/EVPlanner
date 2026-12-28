import EVCore
import EVDomain
import Foundation
import SwiftData

/// `SyncedStore` record for `TripPlan`. Fully flat — `TripPlan.Status` has no
/// associated values, so it maps directly to a `statusRaw` column; no
/// `payload` blob is needed (contrast `TripPlanRevisionRecord`, which does
/// need one for its non-columnar content).
@Model
public final class TripPlanRecord {
    public var id: UUID = UUID()
    public var statusRaw: String = TripPlan.Status.draft.rawValue
    public var isFavorite: Bool = false
    public var headRevisionID: UUID?
    public var vehicleProfileID: UUID = UUID()
    public var createdAt: Date = Date.distantPast
    public var updatedAt: Date = Date.distantPast

    public init(
        id: UUID,
        statusRaw: String,
        isFavorite: Bool,
        headRevisionID: UUID?,
        vehicleProfileID: UUID,
        createdAt: Date,
        updatedAt: Date
    ) {
        self.id = id
        self.statusRaw = statusRaw
        self.isFavorite = isFavorite
        self.headRevisionID = headRevisionID
        self.vehicleProfileID = vehicleProfileID
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

extension TripPlanRecord {
    static func makeRecord(from domain: TripPlan) -> TripPlanRecord {
        TripPlanRecord(
            id: domain.id.rawValue,
            statusRaw: domain.status.rawValue,
            isFavorite: domain.isFavorite,
            headRevisionID: domain.headRevisionID?.rawValue,
            vehicleProfileID: domain.vehicleProfileID.rawValue,
            createdAt: domain.createdAt,
            updatedAt: domain.updatedAt
        )
    }

    func update(from domain: TripPlan) {
        statusRaw = domain.status.rawValue
        isFavorite = domain.isFavorite
        headRevisionID = domain.headRevisionID?.rawValue
        vehicleProfileID = domain.vehicleProfileID.rawValue
        createdAt = domain.createdAt
        updatedAt = domain.updatedAt
    }

    func toDomain() throws -> TripPlan {
        guard let status = TripPlan.Status(rawValue: statusRaw) else {
            throw PersistenceError.invalidRecord("TripPlanRecord.statusRaw: \(statusRaw)")
        }
        return TripPlan(
            id: TripPlanID(rawValue: id),
            status: status,
            isFavorite: isFavorite,
            headRevisionID: headRevisionID.map(TripPlanRevisionID.init(rawValue:)),
            vehicleProfileID: VehicleProfileID(rawValue: vehicleProfileID),
            createdAt: createdAt,
            updatedAt: updatedAt
        )
    }
}
