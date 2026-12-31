import EVApplication
import EVCore
import EVDomain
import EVDesignSystem
import Foundation
import MapKit
import Testing
@testable import EVFeaturePlanning

@Suite("MapShellModel")
@MainActor
struct MapShellModelTests {
    private let berlin = MKCoordinateRegion(
        center: CLLocationCoordinate2D(latitude: 52.52, longitude: 13.4),
        span: MKCoordinateSpan(latitudeDelta: 0.05, longitudeDelta: 0.05)
    )

    @Test func navigatingShowsTheRunningTripNotTheRefusedPlan() {
        let model = makeModel(port: FakeChargingStationPort(result: .success([])))
        let trip = route(), refused = route()

        model.showRoutePreview()
        #expect(model.mapRoutes(planned: [refused], trip: trip) == [refused])

        model.enterNavigating()
        #expect(model.mapRoutes(planned: [refused], trip: trip) == [trip])
        model.showStationDetail(ChargingSiteID())
        #expect(model.mapRoutes(planned: [refused], trip: trip) == [trip])
    }

    @Test func aRunningTripStaysOnTheMapWhileBrowsingAndSearching() {
        let model = makeModel(port: FakeChargingStationPort(result: .success([])))
        let trip = route(), other = route()

        for enter in [model.enterBrowsing, model.enterSearching, model.enterSearchResults] {
            enter()
            #expect(model.mapRoutes(planned: [other], trip: trip) == [trip])
            #expect(model.mapRoutes(planned: [other], trip: nil) == [other])
        }
    }

    private func route() -> RouteCandidate {
        RouteCandidate(polyline: Polyline(coordinates: []), segments: [], expectedTravelTime: .seconds(1), trafficAware: false)
    }

    @Test func startsInBrowsingWithCompactDetent() {
        let model = makeModel(port: FakeChargingStationPort(result: .success([])))

        #expect(model.stage == .browsing)
        #expect(model.detent == .compact)
        #expect(model.cameraRegion == nil)
    }

    @Test func stageTransitionsSetTheExpectedDetent() {
        let model = makeModel(port: FakeChargingStationPort(result: .success([])))

        model.enterSearching()
        #expect(model.stage == .searching)
        #expect(model.detent == .medium)

        model.enterSearchResults()
        #expect(model.stage == .searchResults)
        #expect(model.detent == .medium)

        model.enterNavigating()
        #expect(model.stage == .navigating)
        #expect(model.detent == .compact)

        model.exitNavigating()
        #expect(model.stage == .browsing)
        #expect(model.detent == .compact)

        model.showRoutePreview()
        #expect(model.stage == .routePreview)
        #expect(model.detent == .medium)

        model.editRoute()
        #expect(model.stage == .editingRoute)
        #expect(model.detent == .expanded)

        let stationID = ChargingSiteID()
        model.showStationDetail(stationID)
        #expect(model.stage == .stationDetail(stationID))
        #expect(model.detent == .medium)

        model.enterBrowsing()
        #expect(model.stage == .browsing)
        #expect(model.detent == .compact)
    }

    @Test func dismissStationDetailReturnsToTheStageActiveBeforeItWasShown() {
        let model = makeModel(port: FakeChargingStationPort(result: .success([])))

        model.editRoute()
        #expect(model.stage == .editingRoute)
        #expect(model.detent == .expanded)

        let stationID = ChargingSiteID()
        model.showStationDetail(stationID)
        #expect(model.stage == .stationDetail(stationID))

        model.dismissStationDetail()
        #expect(model.stage == .editingRoute)
        #expect(model.detent == .expanded)
    }

    @Test func dismissStationDetailIsANoOpOutsideStationDetail() {
        let model = makeModel(port: FakeChargingStationPort(result: .success([])))

        model.showRoutePreview()
        model.dismissStationDetail()

        #expect(model.stage == .routePreview)
        #expect(model.detent == .medium)
    }

    @Test func viewportChangeIsDebouncedToASingleSearch() async {
        let port = FakeChargingStationPort(result: .success([]))
        let model = makeModel(port: port)

        model.viewportChanged(to: berlin)
        model.viewportChanged(to: berlin)
        model.viewportChanged(to: berlin)

        // Rapid successive viewport updates (a pan/zoom gesture) must not
        // each trigger their own search before the debounce window elapses.
        #expect(await port.calls.isEmpty)
        await waitUntil { await port.calls.count == 1 }
        #expect(await port.calls.count == 1)
        #expect(await port.calls.first?.connectors == [])
        #expect(model.cameraRegion?.center.latitude == berlin.center.latitude)
        #expect(model.cameraRegion?.center.longitude == berlin.center.longitude)
    }

    @Test func cancelViewportSearchSuppressesAPendingDebouncedSearch() async {
        let port = FakeChargingStationPort(result: .success([]))
        let model = makeModel(port: port)

        model.viewportChanged(to: berlin)
        model.cancelViewportSearch()

        try? await Task.sleep(for: .milliseconds(700))
        #expect(await port.calls.isEmpty)
    }

    @Test func laterViewportChangeSupersedesAnEarlierPendingOne() async {
        let port = FakeChargingStationPort(result: .success([]))
        let model = makeModel(port: port)
        let hamburg = MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 53.55, longitude: 10.0),
            span: MKCoordinateSpan(latitudeDelta: 0.05, longitudeDelta: 0.05)
        )

        model.viewportChanged(to: berlin)
        model.viewportChanged(to: hamburg)

        await waitUntil { await port.calls.count == 1 }
        #expect(await port.calls.count == 1)
        #expect(await port.calls.first?.coordinate.latitude == hamburg.center.latitude)
    }

    @Test func viewportTooLargeStillSearchesAtTheCappedRadiusAndSurfacesHintState() async {
        let port = FakeChargingStationPort(result: .success([]))
        let model = makeModel(port: port)
        let continent = MKCoordinateRegion(
            center: berlin.center,
            span: MKCoordinateSpan(latitudeDelta: 20, longitudeDelta: 20)
        )

        model.viewportChanged(to: continent)
        await waitUntil { await port.calls.count == 1 }

        #expect(model.isViewportTooLarge)
        #expect(await port.calls.first?.radius == .meters(100_000))
    }

    private func makeModel(port: FakeChargingStationPort) -> MapShellModel {
        let stationsModel = ChargingStationsModel(findNearbyStations: FindNearbyChargingStationsUseCase(
            stationPort: port,
            cache: FakeChargingStationCache(),
            clock: FakeChargingClock(now: Date(timeIntervalSince1970: 1_800_000_000))
        ))
        return MapShellModel(chargingStationsModel: stationsModel)
    }
}

@MainActor
private func waitUntil(_ condition: @escaping @MainActor () async -> Bool) async {
    for _ in 0..<200 {
        if await condition() { return }
        try? await Task.sleep(for: .milliseconds(10))
    }
    Issue.record("Timed out waiting for asynchronous state change")
}
