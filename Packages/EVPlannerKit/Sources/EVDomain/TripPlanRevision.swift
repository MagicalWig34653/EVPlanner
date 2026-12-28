import EVCore
import Foundation

/// `TripPlanRevision`s are immutable and append-only — once created, a
/// revision is never updated, only superseded by a new revision referencing
/// it via `parentRevisionID` (ADR-0006). `TripPlan.headRevisionID` is the
/// only mutable pointer.
///
/// The full planned content (route, charging stops, cost, explanation —
/// ADR-0007's versioned "payload") is carried by `route`/`optimizerResult`/
/// `explanation`/`profile`, added in Slice 9 once `PlanTripUseCase` produces
/// real values for them. All four are `Optional`: a revision created before
/// Slice 9 (or one whose `PlanTripUseCase` run hasn't completed) legitimately
/// carries no frozen plan yet — `nil` here is never fabricated data, it is
/// the honest "no plan attached" state, mirrored by
/// `TripPlanRevisionPayloadV1.migrated()` in `EVPersistence`.
public struct TripPlanRevision: Sendable, Codable, Identifiable, Hashable {
    /// `RawRepresentable<String>` is additive for this slice — added so
    /// `EVPersistence.TripPlanRevisionRecord` has a stable, explicit
    /// `reasonRaw` column (ADR-0007's code sample) instead of relying on
    /// `Codable`'s case-name encoding.
    public enum Reason: String, Sendable, Codable, Hashable {
        case initialPlan
        case userEdit
        case checkpointResume
        case trafficReplan
        case stationUnavailable
        case amenityAdded
        case socChanged
    }

    /// Thrown by `init` when the `revisionNumber`/`parentRevisionID` pair
    /// violates the lineage invariant ADR-0006 requires: a Codex review
    /// found the original version of this type accepted any combination
    /// (e.g. `revisionNumber: 1` with a non-nil parent) silently.
    /// Monotonicity *across* a sequence of revisions — "each new revision's
    /// number is the previous head's plus one" — needs the previous
    /// revision as context and is a future `EVApplication` use case's
    /// responsibility (not yet built); this only validates what's checkable
    /// from a single instance's own fields.
    public enum ValidationError: Error, Sendable, Equatable {
        case nonPositiveRevisionNumber(Int)
        case firstRevisionMustHaveNoParent
        case laterRevisionMustHaveParent
    }

    public let id: TripPlanRevisionID
    public let planID: TripPlanID
    public let revisionNumber: Int
    /// `nil` only for a plan's first revision (`revisionNumber == 1`) —
    /// every subsequent revision must reference its parent (ADR-0006).
    public let parentRevisionID: TripPlanRevisionID?
    public let createdAt: Date
    public let reason: Reason
    public let vehicleProfileID: VehicleProfileID
    public let constraint: PlannerConstraint
    /// The frozen plan this revision represents, if one has been computed
    /// and attached (Slice 9). `nil` for a revision with no plan attached
    /// yet — never fabricated.
    public let route: RouteCandidate?
    public let optimizerResult: StopOptimizer.Result?
    public let explanation: PlanExplanation?
    public let profile: OptimizationProfile?

    public init(
        id: TripPlanRevisionID,
        planID: TripPlanID,
        revisionNumber: Int,
        parentRevisionID: TripPlanRevisionID?,
        createdAt: Date,
        reason: Reason,
        vehicleProfileID: VehicleProfileID,
        constraint: PlannerConstraint,
        route: RouteCandidate? = nil,
        optimizerResult: StopOptimizer.Result? = nil,
        explanation: PlanExplanation? = nil,
        profile: OptimizationProfile? = nil
    ) throws(ValidationError) {
        guard revisionNumber > 0 else {
            throw .nonPositiveRevisionNumber(revisionNumber)
        }
        if revisionNumber == 1 {
            guard parentRevisionID == nil else {
                throw .firstRevisionMustHaveNoParent
            }
        } else {
            guard parentRevisionID != nil else {
                throw .laterRevisionMustHaveParent
            }
        }

        self.id = id
        self.planID = planID
        self.revisionNumber = revisionNumber
        self.parentRevisionID = parentRevisionID
        self.createdAt = createdAt
        self.reason = reason
        self.vehicleProfileID = vehicleProfileID
        self.constraint = constraint
        self.route = route
        self.optimizerResult = optimizerResult
        self.explanation = explanation
        self.profile = profile
    }

    private enum CodingKeys: String, CodingKey {
        case id, planID, revisionNumber, parentRevisionID, createdAt, reason, vehicleProfileID, constraint
        case route, optimizerResult, explanation, profile
    }

    /// Custom, not synthesized: `Decodable` synthesis would bypass the
    /// lineage validation in `init` above entirely (it assigns stored
    /// properties directly, never calling a type's own initializer) — a
    /// Codex review found this meant persisted/synced data could still
    /// decode a revision-1-with-a-parent or a later-revision-without-a-
    /// parent even after `init` itself was made validating, since decoding
    /// is a separate code path from calling `init` directly.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let decodedID = try container.decode(TripPlanRevisionID.self, forKey: .id)
        let decodedPlanID = try container.decode(TripPlanID.self, forKey: .planID)
        let decodedRevisionNumber = try container.decode(Int.self, forKey: .revisionNumber)
        let decodedParentRevisionID = try container.decodeIfPresent(TripPlanRevisionID.self, forKey: .parentRevisionID)
        let decodedCreatedAt = try container.decode(Date.self, forKey: .createdAt)
        let decodedReason = try container.decode(Reason.self, forKey: .reason)
        let decodedVehicleProfileID = try container.decode(VehicleProfileID.self, forKey: .vehicleProfileID)
        let decodedConstraint = try container.decode(PlannerConstraint.self, forKey: .constraint)
        // `decodeIfPresent`, not `decode`: data encoded before these four
        // fields existed (any revision from before Slice 9) has none of
        // these keys at all — absent, not merely null — and must still
        // decode successfully with every new field `nil`, the same meaning
        // this type's own memberwise `init` defaults to.
        let decodedRoute = try container.decodeIfPresent(RouteCandidate.self, forKey: .route)
        let decodedOptimizerResult = try container.decodeIfPresent(StopOptimizer.Result.self, forKey: .optimizerResult)
        let decodedExplanation = try container.decodeIfPresent(PlanExplanation.self, forKey: .explanation)
        let decodedProfile = try container.decodeIfPresent(OptimizationProfile.self, forKey: .profile)
        do {
            try self.init(
                id: decodedID,
                planID: decodedPlanID,
                revisionNumber: decodedRevisionNumber,
                parentRevisionID: decodedParentRevisionID,
                createdAt: decodedCreatedAt,
                reason: decodedReason,
                vehicleProfileID: decodedVehicleProfileID,
                constraint: decodedConstraint,
                route: decodedRoute,
                optimizerResult: decodedOptimizerResult,
                explanation: decodedExplanation,
                profile: decodedProfile
            )
        } catch {
            throw DecodingError.dataCorrupted(DecodingError.Context(
                codingPath: decoder.codingPath,
                debugDescription: "Invalid TripPlanRevision lineage",
                underlyingError: error
            ))
        }
    }
}
