import EVApplication
import EVCore
import EVDomain
import Foundation
import MapKit

/// What the map should render for one nearby station or a group of them, at
/// a given viewport. Pure and `Sendable` — no `SwiftUI`/`Map` dependency
/// beyond `MKCoordinateRegion.span`/`CLLocationCoordinate2D`, so the zoom and
/// clustering rules are unit-testable independent of `PlanningMapLayer`.
///
/// the design target: dense views show a mix of labeled and
/// icon-only markers; `UI_VISION.md`: "Marker bei hoher Dichte sinnvoll
/// reduziert oder geclustert werden." SwiftUI's `Map`/`Annotation` has no
/// built-in clustering (`clusteringIdentifier` only exists on
/// `MKMarkerAnnotationView`, the UIKit type), so this grid-based clustering
/// is a deliberate, from-scratch implementation, not a wrapper around a
/// system API.
public enum StationAnnotation: Identifiable, Sendable, Equatable {
    case station(DisclosedChargingStation, category: StationCategory, detail: Detail)
    case cluster(Cluster)

    public enum Detail: Sendable, Equatable {
        /// Shape-only, no symbol, no label. Used when even individual
        /// (unclustered) stations are too dense at this zoom level to
        /// label without clutter (the `maximumIndividualAnnotations` cap).
        case dot
        /// Today's icon-in-shape marker (`ChargingStationMarker`), no text.
        case pin
        /// `pin` plus a provider-name/price pill. `price` is `nil` when no
        /// personal tariff or provider observation could resolve one for
        /// this station — a real, honest state, not a loading placeholder
        /// (there is no price-observation pipeline in this codebase; see
        /// `ResolveStationPricesUseCase`).
        case labeled(price: EffectivePrice?)
    }

    public struct Cluster: Identifiable, Sendable, Equatable {
        public let id: String
        public let coordinate: Coordinate
        public let count: Int
        public let representative: DisclosedChargingStation
        public let representativeCategory: StationCategory
        public let stationIDs: Set<ChargingSiteID>

        public init(
            id: String,
            coordinate: Coordinate,
            count: Int,
            representative: DisclosedChargingStation,
            representativeCategory: StationCategory,
            stationIDs: Set<ChargingSiteID>
        ) {
            self.id = id
            self.coordinate = coordinate
            self.count = count
            self.representative = representative
            self.representativeCategory = representativeCategory
            self.stationIDs = stationIDs
        }
    }

    public var id: String {
        switch self {
        case let .station(station, _, _): "station-\(station.id.rawValue.uuidString)"
        case let .cluster(cluster): cluster.id
        }
    }
}

/// A station's map-marker category, independent of the SwiftUI marker view
/// that renders it — kept here so `StationAnnotationBuilder` (which must not
/// import SwiftUI) and `ChargingStationMarker` (which does) share one
/// vocabulary instead of two parallel enums drifting apart.
public enum StationCategory: Sendable, Equatable, CaseIterable {
    case standard, preferredProvider, plannedStop, restrictedAccess, lowDataQuality, unknownStatus

    /// Higher wins when picking a cluster's representative — a planned stop
    /// or preferred-provider station is more useful to surface than an
    /// arbitrary neighbor, before falling back to raw charging power.
    fileprivate var representativePriority: Int {
        switch self {
        case .plannedStop: 3
        case .preferredProvider: 2
        case .restrictedAccess, .lowDataQuality, .unknownStatus: 0
        case .standard: 1
        }
    }

    /// The single source of truth for turning a station's raw domain state
    /// into a display category — planned-stop membership, access
    /// restriction, data confidence, then preferred-provider match, in that
    /// priority order. Lives here (pure, `SwiftUI`-free) rather than inline
    /// in `PlanningMapLayer` (review finding: this precedence is real
    /// categorization logic, not view-building, and this codebase's own rule
    /// keeps business logic out of views).
    public static func resolve(
        for disclosed: DisclosedChargingStation,
        plannedStopIDs: Set<ChargingSiteID>,
        preferredOrganizationIDs: Set<String>
    ) -> StationCategory {
        let station = disclosed.station
        if plannedStopIDs.contains(station.id) { return .plannedStop }
        if case .customersOnly = station.accessRestriction { return .restrictedAccess }
        if case .restricted = station.accessRestriction { return .restrictedAccess }
        if disclosed.confidence == .uncertain { return .lowDataQuality }
        if station.accessRestriction == nil || station.accessRestriction == .unknown { return .unknownStatus }
        let identities = [station.operatorIdentity] + station.mobilityProviders
        if identities.contains(where: { preferredOrganizationIDs.contains($0.id) }) { return .preferredProvider }
        return .standard
    }
}

/// Derives the zoom-dependent, clustered/labeled set of `StationAnnotation`s
/// to render for a viewport. A pure namespace, not a class — nothing here
/// needs identity or mutable state.
public enum StationAnnotationBuilder {
    /// Below this span diagonal, individual stations render with a
    /// provider/price label (close-zoom pills).
    public static let labeledZoomThreshold = Distance.kilometers(3)
    /// Below this span diagonal (and at/above `labeledZoomThreshold`),
    /// individual stations render as plain icon markers with no text.
    /// At/above it, stations are grid-clustered instead of shown
    /// individually.
    public static let clusteredZoomThreshold = Distance.kilometers(20)

    /// If more than this many stations would render individually (at either
    /// `.pin` or `.labeled` detail), the excess renders as `.dot` instead —
    /// still present and tappable, just visually quieter. Prevents a dense
    /// medium-zoom view from drawing hundreds of full-size markers.
    public static let maximumIndividualAnnotations = 150
    /// Above this many individually-rendered stations, additional ones stop
    /// receiving a provider/price label even though zoom alone would
    /// otherwise grant one — a dense close-zoom view of hundreds of stations
    /// would otherwise draw hundreds of overlapping text pills.
    public static let maximumLabeledAnnotations = 40

    /// - Parameters:
    ///   - stations: Order-independent; the result never depends on input
    ///     order (both within a cluster's representative pick and across
    ///     the returned array's own ordering).
    ///   - category: Injected rather than recomputed here — station
    ///     categorization (planned stop / preferred provider / access /
    ///     data quality) already exists as `PlanningMapLayer`'s
    ///     `category(for:)` and must stay the single source of truth for it.
    ///   - price: Injected for the same reason — `ResolveStationPricesUseCase`
    ///     is the one place that calls `EffectivePriceResolver`.
    public static func annotations(
        for stations: [DisclosedChargingStation],
        in span: MKCoordinateSpan,
        center: Coordinate,
        category: (DisclosedChargingStation) -> StationCategory,
        price: (ChargingSiteID) -> EffectivePrice?
    ) -> [StationAnnotation] {
        guard !stations.isEmpty else { return [] }

        let diagonal = spanDiagonal(span, center: center)

        if diagonal >= clusteredZoomThreshold {
            return cluster(stations, in: span, category: category)
                .map(StationAnnotation.cluster)
        }

        let eligibleForLabel = diagonal < labeledZoomThreshold
        // Same total ordering the cluster path uses to pick a representative
        // (category priority, then power, then a content-derived tiebreak) -
        // a planned-stop/preferred-provider station that would have anchored
        // a cluster must not be the one arbitrarily demoted to `.dot` here
        // (review finding: a plain UUID sort ignored category/power entirely).
        let ordered = stations.sorted { representativeOrder($0, $1, category: category) }

        var labeledCount = 0
        return ordered.enumerated().map { index, station in
            let category = category(station)
            let detail: StationAnnotation.Detail
            if index >= maximumIndividualAnnotations {
                detail = .dot
            } else if eligibleForLabel, labeledCount < maximumLabeledAnnotations {
                labeledCount += 1
                detail = .labeled(price: price(station.id))
            } else {
                detail = .pin
            }
            return .station(station, category: category, detail: detail)
        }
    }

    /// Groups stations into a fixed lat/lon grid whose cell size scales with
    /// the current span, so a cluster always covers roughly the same
    /// on-screen area regardless of zoom level. `gridDivisions` controls how
    /// many cells span the visible latitude range.
    private static func cluster(
        _ stations: [DisclosedChargingStation],
        in span: MKCoordinateSpan,
        category: (DisclosedChargingStation) -> StationCategory
    ) -> [StationAnnotation.Cluster] {
        let gridDivisions = 12.0
        let latitudeCellSize = max(span.latitudeDelta / gridDivisions, .leastNormalMagnitude)
        let longitudeCellSize = max(span.longitudeDelta / gridDivisions, .leastNormalMagnitude)

        var cells: [GridCell: [DisclosedChargingStation]] = [:]
        for station in stations {
            let cell = GridCell(
                latitude: Int((station.station.coordinate.latitude / latitudeCellSize).rounded(.down)),
                longitude: Int((station.station.coordinate.longitude / longitudeCellSize).rounded(.down))
            )
            cells[cell, default: []].append(station)
        }

        return cells.map { cell, members in
            let representative = members.sorted { representativeOrder($0, $1, category: category) }.first!
            // Floating-point addition is commutative but not associative:
            // `reduce(0, +)` over members in their original (network/cache)
            // order can sum in a different grouping than the same members in
            // reversed order, yielding a coordinate that differs in its last
            // bit(s) (review finding). Sorting by a content-derived key first
            // makes the summation order - and therefore the result - only
            // ever depend on cluster membership, never on input order.
            let coordinateOrdered = members.sorted { $0.id.rawValue.uuidString < $1.id.rawValue.uuidString }
            let coordinate = Coordinate(
                latitude: coordinateOrdered.map(\.station.coordinate.latitude).reduce(0, +) / Double(members.count),
                longitude: coordinateOrdered.map(\.station.coordinate.longitude).reduce(0, +) / Double(members.count)
            )
            return StationAnnotation.Cluster(
                id: "cluster-\(cell.latitude)-\(cell.longitude)",
                coordinate: coordinate,
                count: members.count,
                representative: representative,
                representativeCategory: category(representative),
                stationIDs: Set(members.map(\.id))
            )
        }
        // Deterministic output order (cell id), not dictionary iteration
        // order — callers building a `Map`'s `ForEach` need stable identity
        // across re-renders.
        .sorted { $0.id < $1.id }
    }

    /// Total ordering for picking a cluster's representative: planned stop /
    /// preferred provider first, then highest charging power, then a
    /// content-derived (`ChargingSiteID`) tiebreak — never a position-derived
    /// one (`Array.max(by:)`'s classic pitfall: the result would silently
    /// depend on the input array's/dictionary's unspecified iteration order).
    private static func representativeOrder(
        _ lhs: DisclosedChargingStation, _ rhs: DisclosedChargingStation, category: (DisclosedChargingStation) -> StationCategory
    ) -> Bool {
        let lhsCategory = category(lhs).representativePriority
        let rhsCategory = category(rhs).representativePriority
        if lhsCategory != rhsCategory { return lhsCategory > rhsCategory }
        let lhsPower = lhs.station.connectors.map(\.maxPower).max() ?? .zero
        let rhsPower = rhs.station.connectors.map(\.maxPower).max() ?? .zero
        if lhsPower != rhsPower { return lhsPower > rhsPower }
        return lhs.id.rawValue.uuidString < rhs.id.rawValue.uuidString
    }

    private struct GridCell: Hashable { let latitude: Int; let longitude: Int }

    private static func spanDiagonal(_ span: MKCoordinateSpan, center: Coordinate) -> Distance {
        let metersPerDegreeLatitude = 111_320.0
        let latitudeSpanMeters = span.latitudeDelta * metersPerDegreeLatitude
        let longitudeSpanMeters = span.longitudeDelta * metersPerDegreeLatitude * cos(center.latitude * .pi / 180)
        return .meters((latitudeSpanMeters * latitudeSpanMeters + longitudeSpanMeters * longitudeSpanMeters).squareRoot())
    }
}
