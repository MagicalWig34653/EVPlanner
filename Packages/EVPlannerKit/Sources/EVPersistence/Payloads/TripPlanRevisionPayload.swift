import EVCore
import EVDomain
import Foundation

/// The versioned `Codable` snapshot ADR-0007 requires: `TripPlanRevisionRecord`
/// keeps `id`/`planID`/`revisionNumber`/`parentRevisionID`/`createdAt`/
/// `reasonRaw` as real, queryable columns; everything else the revision
/// carries goes here. V1 preserved only `vehicleProfileID` + `constraint`;
/// it remains decodable so existing records can migrate to the current V2
/// in-memory shape.
struct TripPlanRevisionPayloadV1: Sendable, Codable {
    let vehicleProfileID: VehicleProfileID
    let constraint: PlannerConstraint
}

extension TripPlanRevisionPayloadV1 {
    func migrated() -> TripPlanRevisionPayloadV2 {
        TripPlanRevisionPayloadV2(
            vehicleProfileID: vehicleProfileID,
            constraint: constraint,
            route: nil,
            optimizerResult: nil,
            explanation: nil,
            profile: nil
        )
    }
}

struct TripPlanRevisionPayloadV2: Sendable, Codable {
    let vehicleProfileID: VehicleProfileID
    let constraint: PlannerConstraint
    let route: RouteCandidate?
    let optimizerResult: StopOptimizer.Result?
    let explanation: PlanExplanation?
    let profile: OptimizationProfile?
}

/// `schemaVersion`-dispatched decode, per ADR-0007. Older versions migrate to
/// the current in-memory shape; adding payload content never requires changing
/// the SwiftData schema itself.
enum TripPlanRevisionPayload {
    static func decode(schemaVersion: Int, data: Data) throws -> TripPlanRevisionPayloadV2 {
        switch schemaVersion {
        case 1:
            do {
                return try JSONDecoder().decode(TripPlanRevisionPayloadV1.self, from: data).migrated()
            } catch {
                throw PersistenceError.decodingFailed("TripPlanRevisionPayloadV1: \(error)")
            }
        case 2:
            do {
                return try JSONDecoder().decode(TripPlanRevisionPayloadV2.self, from: data)
            } catch {
                throw PersistenceError.decodingFailed("TripPlanRevisionPayloadV2: \(error)")
            }
        default:
            throw PersistenceError.unknownSchemaVersion(schemaVersion)
        }
    }

    static func encode<T: Encodable>(_ payload: T) throws -> Data {
        do {
            return try JSONEncoder().encode(payload)
        } catch {
            throw PersistenceError.encodingFailed("TripPlanRevisionPayload: \(error)")
        }
    }

    /// The schema version this build writes. Reading dispatches on whatever
    /// version is stored in the record, per `decode(schemaVersion:data:)`
    /// above — only writing is pinned to "current."
    static let currentSchemaVersion = 2
}
