import EVCore
import Foundation

/// A route and active trip are durable domain objects, not disposable screen
/// state (`CLAUDE.md`). `TripPlan` is the durable aggregate; the state
/// machine below is exactly `docs/Architecture/03-DOMAIN-MODEL.md`'s
/// `TripPlan.status` diagram.
public struct TripPlan: Sendable, Codable, Identifiable, Hashable {
    /// `RawRepresentable<String>` is additive for this slice — added so
    /// `EVPersistence.TripPlanRecord` has a stable, explicit string to persist
    /// instead of relying on `Codable`'s case-name encoding (which is not
    /// guaranteed stable across refactors the way an explicit raw value is).
    public enum Status: String, Sendable, Codable, Hashable, CaseIterable {
        case draft
        case planned
        case active
        case completed
        case archived
    }

    /// Thrown by `transitioning(to:)` for any transition not present in
    /// `allowedTransitions` — never a silent no-op
    /// (`docs/Architecture/07-TESTING-STRATEGY.md`).
    public enum TransitionError: Error, Sendable, Equatable {
        case forbidden(from: Status, to: Status)
    }

    public let id: TripPlanID
    public private(set) var status: Status

    /// Orthogonal to `status`, never part of the transition graph — see
    /// ADR-0018 for why this deviates from `docs/product/PRODUCT_SPEC.md`'s
    /// literal wording (a single status enum including `favorite`).
    public var isFavorite: Bool

    /// `nil` until the first revision is created; starting navigation
    /// requires this to be non-nil (`ActiveTrip.starting(from:)`).
    public var headRevisionID: TripPlanRevisionID?
    public var vehicleProfileID: VehicleProfileID
    public let createdAt: Date
    public var updatedAt: Date

    public init(
        id: TripPlanID,
        status: Status,
        isFavorite: Bool,
        headRevisionID: TripPlanRevisionID?,
        vehicleProfileID: VehicleProfileID,
        createdAt: Date,
        updatedAt: Date
    ) {
        self.id = id
        self.status = status
        self.isFavorite = isFavorite
        self.headRevisionID = headRevisionID
        self.vehicleProfileID = vehicleProfileID
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    /// `draft → planned → active → completed`, `{draft, planned} →
    /// archived`, `completed → archived`. `archived` is terminal.
    public static let allowedTransitions: [Status: Set<Status>] = [
        .draft: [.planned, .archived],
        .planned: [.active, .archived],
        .active: [.completed],
        .completed: [.archived],
        .archived: [],
    ]

    /// Returns a copy of `self` with `status` set to `newStatus`, if the
    /// transition is allowed; throws `TransitionError.forbidden` otherwise.
    public func transitioning(to newStatus: Status) throws(TransitionError) -> TripPlan {
        guard Self.allowedTransitions[status, default: []].contains(newStatus) else {
            throw .forbidden(from: status, to: newStatus)
        }
        var copy = self
        copy.status = newStatus
        return copy
    }
}
