import EVApplication
import EVCore
import EVDomain
import Foundation
import Testing
@testable import EVMapKitAdapters

@Suite("MapKit directions adapter")
struct MapKitDirectionsAdapterTests {
    @Test func directRouteRequestsAlternativesOnce() async throws {
        let source = FakeRouteSource(results: [.success(DirectionsFixtures.singleRoute())])
        let adapter = MapKitDirectionsAdapter(routeSource: source, makeCandidateID: { candidateID(1) })

        let candidates = try await adapter.route(for: request())
        let calls = await source.calls

        #expect(candidates.count == 1)
        #expect(calls.count == 1)
        #expect(calls[0].query.requestsAlternateRoutes)
    }

    @Test func oneWaypointStitchesTwoLegs() async throws {
        let first = DirectionsFixtures.singleRoute(travelTimeSeconds: 300)
        let second = DirectionsFixtures.singleRoute(travelTimeSeconds: 420)
        let source = FakeRouteSource(results: [.success(first), .success(second)])
        let ids = CandidateIDSequence([candidateID(1), candidateID(2), candidateID(3)])
        let adapter = MapKitDirectionsAdapter(routeSource: source, makeCandidateID: { ids.next() })
        let waypoint = Waypoint(coordinate: Coordinate(latitude: 52.6, longitude: 13.5))

        let result = try await adapter.route(for: request(waypoints: [waypoint]))
        let calls = await source.calls
        let candidate = try #require(result.first)
        let expectedSegmentCount = try mapDirectionsResponse(first, makeCandidateID: { candidateID(10) })[0].segments.count
            + mapDirectionsResponse(second, makeCandidateID: { candidateID(11) })[0].segments.count

        #expect(result.count == 1)
        #expect(calls.count == 2)
        #expect(calls.map(\.query.requestsAlternateRoutes) == [false, false])
        #expect(calls[0].query.destination == waypoint.coordinate)
        #expect(calls[1].query.origin == waypoint.coordinate)
        #expect(candidate.segments.count == expectedSegmentCount)
        #expect(candidate.expectedTravelTime == .seconds(720))
        #expect(candidate.id == candidateID(3))
    }

    @Test func twoWaypointsRequestsThreeLegsInOrder() async throws {
        let response = DirectionsFixtures.singleRoute()
        let source = FakeRouteSource(results: [.success(response), .success(response), .success(response)])
        let ids = CandidateIDSequence([candidateID(1), candidateID(2), candidateID(3), candidateID(4)])
        let adapter = MapKitDirectionsAdapter(routeSource: source, makeCandidateID: { ids.next() })
        let first = Waypoint(coordinate: Coordinate(latitude: 52.6, longitude: 13.5))
        let second = Waypoint(coordinate: Coordinate(latitude: 52.7, longitude: 13.6))
        let routeRequest = request(waypoints: [first, second])

        _ = try await adapter.route(for: routeRequest)
        let calls = await source.calls

        #expect(calls.count == 3)
        #expect(calls.map(\.query.origin) == [routeRequest.origin.coordinate, first.coordinate, second.coordinate])
        #expect(calls.map(\.query.destination) == [first.coordinate, second.coordinate, routeRequest.destination.coordinate])
        #expect(calls.allSatisfy { !$0.query.requestsAlternateRoutes })
    }

    @Test func secondLegFailureStopsBeforeThirdLeg() async {
        let failure = URLError(.timedOut)
        let source = FakeRouteSource(results: [
            .success(DirectionsFixtures.singleRoute()),
            .failure(failure),
            .success(DirectionsFixtures.singleRoute()),
        ])
        let adapter = MapKitDirectionsAdapter(routeSource: source, makeCandidateID: { candidateID(1) })
        let waypoints = [
            Waypoint(coordinate: Coordinate(latitude: 52.6, longitude: 13.5)),
            Waypoint(coordinate: Coordinate(latitude: 52.7, longitude: 13.6)),
        ]

        do {
            _ = try await adapter.route(for: request(waypoints: waypoints))
            Issue.record("Expected transportFailure")
        } catch DirectionsError.transportFailure {
            // Expected.
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
        #expect(await source.calls.count == 2)
    }

    @Test func emptyLegResponseThrowsNoRouteFound() async {
        let source = FakeRouteSource(results: [.success(DirectionsFixtures.empty)])
        let adapter = MapKitDirectionsAdapter(routeSource: source, makeCandidateID: { candidateID(1) })

        await #expect(throws: DirectionsError.noRouteFound) {
            try await adapter.route(for: request())
        }
    }

    @Test func invalidCoordinateNeverCallsSource() async {
        let source = FakeRouteSource(results: [.success(DirectionsFixtures.singleRoute())])
        let adapter = MapKitDirectionsAdapter(routeSource: source, makeCandidateID: { candidateID(1) })
        let invalidWaypoint = Waypoint(coordinate: Coordinate(latitude: .nan, longitude: 0))

        await #expect(throws: DirectionsError.self) {
            try await adapter.route(for: request(waypoints: [invalidWaypoint]))
        }
        #expect(await source.calls.isEmpty)
    }

    @Test func avoidsTollsAndHighwaysArePassedThroughToEveryLeg() async throws {
        let response = DirectionsFixtures.singleRoute()
        let source = FakeRouteSource(results: [.success(response), .success(response)])
        let ids = CandidateIDSequence([candidateID(1), candidateID(2), candidateID(3)])
        let adapter = MapKitDirectionsAdapter(routeSource: source, makeCandidateID: { ids.next() })
        let waypoint = Waypoint(coordinate: Coordinate(latitude: 52.6, longitude: 13.5))

        _ = try await adapter.route(for: request(waypoints: [waypoint], avoidsTolls: true, avoidsHighways: true))
        let calls = await source.calls

        #expect(calls.count == 2)
        #expect(calls.allSatisfy { $0.query.avoidsTolls })
        #expect(calls.allSatisfy { $0.query.avoidsHighways })
    }

    @Test func avoidanceDefaultsToFalseWhenUnset() async throws {
        let source = FakeRouteSource(results: [.success(DirectionsFixtures.singleRoute())])
        let adapter = MapKitDirectionsAdapter(routeSource: source, makeCandidateID: { candidateID(1) })

        _ = try await adapter.route(for: request())
        let calls = await source.calls

        #expect(calls[0].query.avoidsTolls == false)
        #expect(calls[0].query.avoidsHighways == false)
    }

    @Test func cancellationBeforeRouteCallNeverCallsSource() async {
        let source = FakeRouteSource(results: [.success(DirectionsFixtures.singleRoute())])
        let adapter = MapKitDirectionsAdapter(routeSource: source, makeCandidateID: { candidateID(1) })
        let task = Task {
            while !Task.isCancelled {
                await Task.yield()
            }
            return try await adapter.route(for: request())
        }
        task.cancel()

        do {
            _ = try await task.value
            Issue.record("Expected CancellationError")
        } catch is CancellationError {
            // Expected.
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
        #expect(await source.calls.isEmpty)
    }
}

private func request(waypoints: [Waypoint] = [], avoidsTolls: Bool = false, avoidsHighways: Bool = false) -> RouteRequest {
    RouteRequest(
        origin: Waypoint(coordinate: Coordinate(latitude: 52.5, longitude: 13.4)),
        destination: Waypoint(coordinate: Coordinate(latitude: 52.8, longitude: 13.7)),
        waypoints: waypoints,
        departureDate: Date(timeIntervalSince1970: 1_700_000_000),
        vehicleProfileID: VehicleProfileID(rawValue: UUID(uuidString: "00000000-0000-0000-0000-000000000099")!),
        avoidsTolls: avoidsTolls,
        avoidsHighways: avoidsHighways
    )
}
