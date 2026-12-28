import EVCore
import Foundation

/// Defaults and route-avoidance rules for planning, per `docs/ui/UI_VISION.md`'s
/// Profile "Navigation" section. Every field here is wired into actual
/// planning/routing behavior, never display-only: `minimumStateOfCharge`/
/// `minimumStationPower` feed `PlannerConstraint`, `defaultOptimizationProfileID`
/// preselects a `RouteComparisonModel` profile, and `avoidsTolls`/
/// `avoidsHighways` reach `MKDirections.Request.tollPreference`/
/// `.highwayPreference` through `RouteRequest`.
///
/// "Fähren vermeiden" is deliberately absent: `MKDirections.Request` has no
/// ferry-avoidance API at all (verified against the installed MapKit
/// headers), so offering a toggle with no possible effect would be exactly
/// the silent no-op `CLAUDE.md` forbids. `ProfileSheetView`'s Navigation
/// screen simply has no ferry control at all — the same "hide the
/// unsupported affordance entirely" precedent `StationDetailSheetView`
/// already uses for `onAddToRoute`, not a control paired with an
/// explanatory note.
public struct NavigationPreferences: Sendable, Codable, Hashable {
    /// `OptimizationProfile.id` (e.g. `"balanced"`) — no dedicated ID type
    /// exists for that catalog; `RouteComparisonModel.selectProfile(id:)`
    /// already takes a plain `String`.
    public var defaultOptimizationProfileID: String?
    public var minimumStateOfCharge: StateOfCharge
    public var minimumStationPower: Power?
    public var avoidsTolls: Bool
    public var avoidsHighways: Bool

    public init(
        defaultOptimizationProfileID: String? = nil,
        minimumStateOfCharge: StateOfCharge = StateOfCharge(percentage: 10),
        minimumStationPower: Power? = nil,
        avoidsTolls: Bool = false,
        avoidsHighways: Bool = false
    ) {
        self.defaultOptimizationProfileID = defaultOptimizationProfileID
        self.minimumStateOfCharge = minimumStateOfCharge
        self.minimumStationPower = minimumStationPower
        self.avoidsTolls = avoidsTolls
        self.avoidsHighways = avoidsHighways
    }
}

/// Map display defaults, per `docs/ui/UI_VISION.md`'s map-mode selection.
/// Seeds `PlanningMapLayer`'s initial style; the in-session control can still
/// change it without writing back here on every toggle.
public struct MapPreferences: Sendable, Codable, Hashable {
    public var displayMode: MapDisplayMode
    public var showsTraffic: Bool

    public init(displayMode: MapDisplayMode = .standard, showsTraffic: Bool = false) {
        self.displayMode = displayMode
        self.showsTraffic = showsTraffic
    }
}

/// A single per-device/synced settings aggregate — there is exactly one
/// value per user, not a collection, so unlike every other `EVDomain`
/// aggregate this has no dedicated `Identifiable` id type; `EVPersistence`
/// stores it at one well-known singleton row.
public struct UserPreferences: Sendable, Codable, Hashable {
    public var navigation: NavigationPreferences
    public var map: MapPreferences
    /// The car route planning computes with; `nil` until one is chosen.
    public var selectedVehicleID: VehicleProfileID?

    public init(navigation: NavigationPreferences = NavigationPreferences(), map: MapPreferences = MapPreferences(), selectedVehicleID: VehicleProfileID? = nil) {
        self.selectedVehicleID = selectedVehicleID
        self.navigation = navigation
        self.map = map
    }
}
