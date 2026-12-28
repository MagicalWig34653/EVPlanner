import EVCore
import EVDomain
import Foundation
import SwiftData

/// `SyncedStore` record for `TripPlanRevision` — exactly ADR-0007's own code
/// sample: queryable columns (`id`, `planID`, `revisionNumber`,
/// `parentRevisionID`, `createdAt`, `reasonRaw`, `schemaVersion`) plus a
/// versioned `payload` blob for everything else. Deliberately has no
/// `update(from:)` — revisions are immutable and append-only (ADR-0006);
/// `PersistenceStore.appendRevision` only ever inserts a new record, never
/// looks one up to update.
@Model
public final class TripPlanRevisionRecord {
    public var id: UUID = UUID()
    public var planID: UUID = UUID()
    public var revisionNumber: Int = 1
    public var parentRevisionID: UUID?
    public var createdAt: Date = Date.distantPast
    public var reasonRaw: String = TripPlanRevision.Reason.initialPlan.rawValue
    public var schemaVersion: Int = TripPlanRevisionPayload.currentSchemaVersion
    @Attribute(.externalStorage) public var payload: Data = Data()

    public init(
        id: UUID,
        planID: UUID,
        revisionNumber: Int,
        parentRevisionID: UUID?,
        createdAt: Date,
        reasonRaw: String,
        schemaVersion: Int,
        payload: Data
    ) {
        self.id = id
        self.planID = planID
        self.revisionNumber = revisionNumber
        self.parentRevisionID = parentRevisionID
        self.createdAt = createdAt
        self.reasonRaw = reasonRaw
        self.schemaVersion = schemaVersion
        self.payload = payload
    }
}

extension TripPlanRevisionRecord {
    static func makeRecord(from domain: TripPlanRevision) throws -> TripPlanRevisionRecord {
        let payloadV2 = TripPlanRevisionPayloadV2(
            vehicleProfileID: domain.vehicleProfileID,
            constraint: domain.constraint,
            route: domain.route,
            optimizerResult: domain.optimizerResult,
            explanation: domain.explanation,
            profile: domain.profile
        )
        return TripPlanRevisionRecord(
            id: domain.id.rawValue,
            planID: domain.planID.rawValue,
            revisionNumber: domain.revisionNumber,
            parentRevisionID: domain.parentRevisionID?.rawValue,
            createdAt: domain.createdAt,
            reasonRaw: domain.reason.rawValue,
            schemaVersion: TripPlanRevisionPayload.currentSchemaVersion,
            payload: try TripPlanRevisionPayload.encode(payloadV2)
        )
    }

    func toDomain() throws -> TripPlanRevision {
        guard let reason = TripPlanRevision.Reason(rawValue: reasonRaw) else {
            throw PersistenceError.invalidRecord("TripPlanRevisionRecord.reasonRaw: \(reasonRaw)")
        }
        let payloadV2 = try TripPlanRevisionPayload.decode(schemaVersion: schemaVersion, data: payload)
        do {
            return try TripPlanRevision(
                id: TripPlanRevisionID(rawValue: id),
                planID: TripPlanID(rawValue: planID),
                revisionNumber: revisionNumber,
                parentRevisionID: parentRevisionID.map(TripPlanRevisionID.init(rawValue:)),
                createdAt: createdAt,
                reason: reason,
                vehicleProfileID: payloadV2.vehicleProfileID,
                constraint: payloadV2.constraint,
                route: payloadV2.route,
                optimizerResult: payloadV2.optimizerResult,
                explanation: payloadV2.explanation,
                profile: payloadV2.profile
            )
        } catch {
            throw PersistenceError.invalidRecord("TripPlanRevisionRecord lineage: \(error)")
        }
    }
}
