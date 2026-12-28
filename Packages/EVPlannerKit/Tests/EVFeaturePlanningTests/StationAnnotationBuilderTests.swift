import EVApplication
import EVCore
import EVDomain
import Foundation
import MapKit
import Testing
@testable import EVFeaturePlanning

@Suite("StationAnnotationBuilder")
struct StationAnnotationBuilderTests {
    @Test func emptyInputProducesNoAnnotations() {
        let result = StationAnnotationBuilder.annotations(
            for: [], in: span(latitudeDelta: 0.01), center: hamburg,
            category: { _ in .standard }, price: { _ in nil }
        )
        #expect(result.isEmpty)
    }

    @Test func wideZoomClustersEverything() {
        let stations = [station(offset: (0, 0)), station(offset: (0.0001, 0.0001)), station(offset: (0.0002, 0))]
        let result = StationAnnotationBuilder.annotations(
            for: stations, in: span(latitudeDelta: 1.0), center: hamburg,
            category: { _ in .standard }, price: { _ in nil }
        )
        #expect(result.count == 1)
        guard case let .cluster(cluster) = result[0] else { Issue.record("expected a cluster"); return }
        #expect(cluster.count == 3)
        #expect(cluster.stationIDs.count == 3)
    }

    @Test func mediumZoomShowsUnlabeledPins() {
        let stations = [station(offset: (0, 0)), station(offset: (0.01, 0.01))]
        let result = StationAnnotationBuilder.annotations(
            for: stations, in: span(latitudeDelta: 0.1), center: hamburg,
            category: { _ in .standard }, price: { _ in nil }
        )
        #expect(result.count == 2)
        for annotation in result {
            guard case let .station(_, _, detail) = annotation else { Issue.record("expected a station"); continue }
            #expect(detail == .pin)
        }
    }

    @Test func closeZoomLabelsStationsWithResolvedPrice() {
        let priced = station(offset: (0, 0))
        let unpriced = station(offset: (0.001, 0.001))
        let price = EffectivePrice(
            amount: Money(minorUnits: 4_500, currency: CurrencyCode(raw: "EUR")),
            range: nil, source: .personalTariff, confidence: .verified,
            explanation: PlanExplanation.Fact(stage: .priceResolution, statement: "test", appliedRule: "test")
        )
        let result = StationAnnotationBuilder.annotations(
            for: [priced, unpriced], in: span(latitudeDelta: 0.01), center: hamburg,
            category: { _ in .standard }, price: { $0 == priced.id ? price : nil }
        )
        #expect(result.count == 2)
        let details = Dictionary(uniqueKeysWithValues: result.compactMap { annotation -> (ChargingSiteID, StationAnnotation.Detail)? in
            guard case let .station(station, _, detail) = annotation else { return nil }
            return (station.id, detail)
        })
        #expect(details[priced.id] == .labeled(price: price))
        #expect(details[unpriced.id] == .labeled(price: nil))
    }

    @Test func clusterRepresentativePrefersPlannedStopOverPreferredProviderOverPower() {
        let standard = station(offset: (0, 0), maxPowerKilowatts: 350)
        let preferred = station(offset: (0.0001, 0), maxPowerKilowatts: 50)
        let plannedStop = station(offset: (0.0002, 0), maxPowerKilowatts: 20)
        let category: (DisclosedChargingStation) -> StationCategory = {
            switch $0.id {
            case preferred.id: .preferredProvider
            case plannedStop.id: .plannedStop
            default: .standard
            }
        }

        let result = StationAnnotationBuilder.annotations(
            for: [standard, preferred, plannedStop], in: span(latitudeDelta: 1.0), center: hamburg,
            category: category, price: { _ in nil }
        )
        guard case let .cluster(cluster) = result.first else { Issue.record("expected a cluster"); return }
        #expect(cluster.representative.id == plannedStop.id)
        #expect(cluster.representativeCategory == .plannedStop)
    }

    @Test func clusterRepresentativeTieBreaksOnPowerThenStationID() {
        let low = station(offset: (0, 0), maxPowerKilowatts: 50)
        let high = station(offset: (0.0001, 0), maxPowerKilowatts: 150)

        let result = StationAnnotationBuilder.annotations(
            for: [low, high], in: span(latitudeDelta: 1.0), center: hamburg,
            category: { _ in .standard }, price: { _ in nil }
        )
        guard case let .cluster(cluster) = result.first else { Issue.record("expected a cluster"); return }
        #expect(cluster.representative.id == high.id)
    }

    @Test func clusteringIsIndependentOfInputOrder() {
        let a = station(offset: (0, 0), maxPowerKilowatts: 50)
        let b = station(offset: (0.0001, 0.0001), maxPowerKilowatts: 150)
        let c = station(offset: (5, 5), maxPowerKilowatts: 100)

        let forward = StationAnnotationBuilder.annotations(
            for: [a, b, c], in: span(latitudeDelta: 1.0), center: hamburg,
            category: { _ in .standard }, price: { _ in nil }
        )
        let reversed = StationAnnotationBuilder.annotations(
            for: [c, b, a], in: span(latitudeDelta: 1.0), center: hamburg,
            category: { _ in .standard }, price: { _ in nil }
        )
        #expect(forward == reversed)
    }

    @Test func overflowBeyondIndividualCapRendersAsDots() {
        let stations = (0..<(StationAnnotationBuilder.maximumIndividualAnnotations + 5)).map {
            station(offset: (Double($0) * 0.001, 0))
        }
        let result = StationAnnotationBuilder.annotations(
            for: stations, in: span(latitudeDelta: 0.1), center: hamburg,
            category: { _ in .standard }, price: { _ in nil }
        )
        let dotCount = result.filter {
            if case .station(_, _, .dot) = $0 { return true }
            return false
        }.count
        #expect(dotCount == 5)
    }

    /// Review finding: the individual-cap ordering used a plain UUID sort,
    /// independent of category/power, so a planned-stop station among many
    /// standard ones could be arbitrarily demoted to `.dot` purely because
    /// its UUID sorted late. It must always survive at full `.pin`/`.labeled`
    /// detail ahead of same-or-lower-priority peers, exactly like it would
    /// have won representative selection had these all landed in one cluster.
    @Test func plannedStopSurvivesTheIndividualCapAheadOfStandardStations() {
        let plannedStop = station(offset: (0, 0))
        let standardStations = (0..<StationAnnotationBuilder.maximumIndividualAnnotations).map {
            station(offset: (Double($0 + 1) * 0.001, 0))
        }
        let category: (DisclosedChargingStation) -> StationCategory = { $0.id == plannedStop.id ? .plannedStop : .standard }

        let result = StationAnnotationBuilder.annotations(
            for: standardStations + [plannedStop], in: span(latitudeDelta: 0.1), center: hamburg,
            category: category, price: { _ in nil }
        )

        let plannedStopDetail = result.compactMap { annotation -> StationAnnotation.Detail? in
            guard case let .station(station, _, detail) = annotation, station.id == plannedStop.id else { return nil }
            return detail
        }.first
        #expect(plannedStopDetail == .pin)
    }

    /// Review finding: cluster coordinates summed members in their original
    /// (network/cache) order; floating-point addition is commutative but not
    /// associative, so a 3+-member cluster's averaged coordinate could differ
    /// in its last bit(s) depending purely on input order. Uses fractional
    /// offsets (not `0`) so a summation-order difference would actually be
    /// observable rather than accidentally cancelling out.
    @Test func clusterCoordinateIsIndependentOfInputOrderWithThreeOrMoreMembers() {
        let a = station(offset: (0.01, 0.02))
        let b = station(offset: (0.03, 0.011))
        let c = station(offset: (0.017, 0.033))

        let forward = StationAnnotationBuilder.annotations(
            for: [a, b, c], in: span(latitudeDelta: 1.0), center: hamburg,
            category: { _ in .standard }, price: { _ in nil }
        )
        let reversed = StationAnnotationBuilder.annotations(
            for: [c, b, a], in: span(latitudeDelta: 1.0), center: hamburg,
            category: { _ in .standard }, price: { _ in nil }
        )

        guard case let .cluster(forwardCluster) = forward.first, case let .cluster(reversedCluster) = reversed.first else {
            Issue.record("expected a single cluster in both orderings"); return
        }
        #expect(forwardCluster.coordinate == reversedCluster.coordinate)
    }

    @Test func labeledCountIsCappedEvenAtCloseZoom() {
        let stations = (0..<(StationAnnotationBuilder.maximumLabeledAnnotations + 3)).map {
            station(offset: (Double($0) * 0.0001, 0))
        }
        let result = StationAnnotationBuilder.annotations(
            for: stations, in: span(latitudeDelta: 0.01), center: hamburg,
            category: { _ in .standard }, price: { _ in nil }
        )
        let labeledCount = result.filter {
            if case .station(_, _, .labeled) = $0 { return true }
            return false
        }.count
        let pinCount = result.filter {
            if case .station(_, _, .pin) = $0 { return true }
            return false
        }.count
        #expect(labeledCount == StationAnnotationBuilder.maximumLabeledAnnotations)
        #expect(pinCount == 3)
    }

    private let hamburg = Coordinate(latitude: 53.55, longitude: 10.0)

    private func span(latitudeDelta: Double) -> MKCoordinateSpan {
        MKCoordinateSpan(latitudeDelta: latitudeDelta, longitudeDelta: latitudeDelta)
    }

    private func station(offset: (Double, Double), maxPowerKilowatts: Double = 150) -> DisclosedChargingStation {
        let source = ChargingDataObservation.SourceID(raw: "goingelectric")
        let station = ChargingStation(
            id: ChargingSiteID(),
            coordinate: Coordinate(latitude: hamburg.latitude + offset.0, longitude: hamburg.longitude + offset.1),
            operatorIdentity: OrganizationIdentity(id: "voltpark", displayName: "Voltpark", role: .chargePointOperator),
            connectors: [ConnectorCapability(connectorType: .ccs, maxPower: .kilowatts(maxPowerKilowatts))],
            accessRestriction: .publicAccess,
            observations: [
                .init(source: source, upstreamStationID: UUID().uuidString, fetchedAt: Date(timeIntervalSince1970: 1_800_000_000), freshness: .fresh, detailURL: nil),
            ],
            identity: ChargingSiteIdentity(confidence: .verified, mergedFrom: [source])
        )
        return try! DisclosedChargingStation(
            station: station,
            fetchedAt: Date(timeIntervalSince1970: 1_800_000_000),
            asOf: Date(timeIntervalSince1970: 1_800_000_000)
        )
    }
}
