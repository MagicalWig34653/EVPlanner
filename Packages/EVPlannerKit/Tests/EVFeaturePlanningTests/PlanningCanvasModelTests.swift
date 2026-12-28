import EVApplication
import EVCore
import EVDomain
import Foundation
import Testing
@testable import EVFeaturePlanning

@Suite("PlanningCanvasModel")
@MainActor
struct PlanningCanvasModelTests {
    @Test func beginsIdleAndSearchesOriginAndDestination() async throws {
        let origin = place("Berlin", latitude: 52.52)
        let destination = place("Munich", latitude: 48.14)
        let originPort = FakePlaceSearchPort(result: .success([origin]))
        let model = makeModel(placeSearch: originPort)

        model.originQuery = " Berlin "
        model.searchOrigin()
        #expect(model.originSearchState == .searching)
        await waitUntil { model.originSearchState == .idle }
        #expect(model.originResults == [origin])
        #expect(await originPort.calls == [.init(query: "Berlin", near: nil, limit: 10)])

        let destinationPort = FakePlaceSearchPort(result: .success([destination]))
        let destinationModel = makeModel(placeSearch: destinationPort)
        destinationModel.destinationQuery = "Munich"
        destinationModel.searchDestination()
        #expect(destinationModel.destinationSearchState == .searching)
        await waitUntil { destinationModel.destinationSearchState == .idle }
        #expect(destinationModel.destinationResults == [destination])
    }

    @Test func originAndDestinationSearchesRunIndependently() async {
        let origin = place("Berlin", latitude: 52.52)
        let destination = place("Munich", latitude: 48.14)
        let port = FakePlaceSearchPort(behavior: .uncancellable)
        let model = makeModel(placeSearch: port)

        model.originQuery = "Berlin"
        model.searchOrigin()
        await waitUntil { await port.calls.count == 1 }
        #expect(model.originSearchState == .searching)

        model.destinationQuery = "Munich"
        model.searchDestination()
        await waitUntil { await port.calls.count == 2 }
        #expect(model.originSearchState == .searching, "Starting a destination search must not disturb an in-flight origin search")
        #expect(model.destinationSearchState == .searching)

        await port.resumeUncancellable(with: .success([origin]))
        await waitUntil { model.originSearchState == .idle }
        #expect(model.originResults == [origin])
        #expect(model.destinationSearchState == .searching, "Origin completing must not disturb the still-in-flight destination search")

        await port.resumeUncancellable(with: .success([destination]))
        await waitUntil { model.destinationSearchState == .idle }
        #expect(model.destinationResults == [destination])
    }

    @Test func mapsEveryPlaceSearchErrorToItsPlanningFailure() async {
        let cases: [(PlaceSearchError, PlanningFailure)] = [
            (.invalidRequest("bad"), .placeSearchInvalidRequest("bad")),
            (.noResults, .placeSearchNoResults),
            (.rateLimited, .placeSearchRateLimited),
            (.transportFailure("offline"), .placeSearchTransportFailure("offline")),
            (.providerFailure("provider"), .placeSearchProviderFailure("provider")),
            (.invalidResponse("payload"), .placeSearchInvalidResponse("payload")),
        ]

        for (error, expected) in cases {
            let model = makeModel(placeSearch: FakePlaceSearchPort(result: .failure(error)))
            model.originQuery = "Berlin"
            model.searchOrigin()
            await waitUntil { model.originSearchState == .failed(expected) }
            #expect(model.originSearchState == .failed(expected))
        }
    }

    @Test func mapsUnexpectedSearchErrors() async {
        let model = makeModel(placeSearch: FakePlaceSearchPort(result: .failure(FixtureError.broken)))
        model.originQuery = "Berlin"
        model.searchOrigin()
        await waitUntil { if case .failed(.unexpected) = model.originSearchState { true } else { false } }
        guard case .failed(.unexpected) = model.originSearchState else {
            Issue.record("Expected unexpected failure")
            return
        }
    }

    @Test func onAppearMapsRepositoryFailureAndNeverInventsAVehicle() async {
        let failingModel = makeModel(repository: FakeVehicleProfileRepository(failure: FixtureError.broken))
        await failingModel.onAppear()
        guard case .vehicleProfilesUnavailable = failingModel.vehicleProfilesFailure else {
            Issue.record("Expected vehicleProfilesUnavailable")
            return
        }

        let emptyRepository = FakeVehicleProfileRepository()
        let model = makeModel(repository: emptyRepository)
        await model.onAppear()
        #expect(model.vehicleProfiles.isEmpty)
        #expect(model.selectedVehicleID == nil)
        #expect(await emptyRepository.calls == [.fetchAll])
    }

    @Test func applyTakesOverTheCarsAndTheChoiceMadeInTheProfile() {
        let first = vehicle()
        let second = vehicle()
        let model = makeModel()

        model.apply(vehicleProfiles: [first, second], selectedVehicleID: second.id)

        #expect(model.vehicleProfiles == [first, second])
        #expect(model.selectedVehicleID == second.id)
    }

    @Test func onAppearPreservesValidSelectionAndReplacesInvalidSelection() async {
        let profile = vehicle()
        let repository = FakeVehicleProfileRepository(profiles: [profile])
        let model = makeModel(repository: repository)
        model.selectedVehicleID = profile.id
        await model.onAppear()
        #expect(model.selectedVehicleID == profile.id)

        model.selectedVehicleID = VehicleProfileID()
        await model.onAppear()
        #expect(model.selectedVehicleID == profile.id)
    }

    @Test func cancellingSearchIgnoresALateArrivingResult() async {
        let search = FakePlaceSearchPort(behavior: .uncancellable)
        let model = makeModel(placeSearch: search)

        model.originQuery = "Berlin"
        model.searchOrigin()
        await waitUntil { await search.calls.count == 1 }
        #expect(model.originSearchState == .searching)

        model.cancelSearch(.origin)
        #expect(model.originSearchState == .idle)

        // The fake ignores cancellation, so only the model's generation guard
        // can stop this late result.
        await search.resumeUncancellable(with: .success([place("Late result", latitude: 1)]))
        for _ in 0..<50 { await Task.yield() }
        #expect(model.originSearchState == .idle, "A cancelled search's late result must not resurrect .searching or .failed")
        #expect(model.originResults.isEmpty, "A cancelled search's late result must not populate results")
    }

    @Test func selectedPlacesArePlainAssignableModelState() {
        let model = makeModel()
        let origin = place("Berlin", latitude: 52.52)
        let destination = place("Munich", latitude: 48.14)

        model.selectedOrigin = origin
        model.selectedDestination = destination

        #expect(model.selectedOrigin == origin)
        #expect(model.selectedDestination == destination)
    }
}

private enum FixtureError: Error, Sendable { case broken }

@MainActor
private func makeModel(
    placeSearch: FakePlaceSearchPort = FakePlaceSearchPort(result: .success([])),
    repository: FakeVehicleProfileRepository = FakeVehicleProfileRepository()
) -> PlanningCanvasModel {
    PlanningCanvasModel(
        searchPlaces: SearchPlacesUseCase(placeSearch: placeSearch),
        vehicleProfiles: repository
    )
}

@MainActor
private func waitUntil(_ condition: @escaping @MainActor () async -> Bool) async {
    for _ in 0..<1_000 {
        if await condition() { return }
        await Task.yield()
    }
    Issue.record("Timed out waiting for asynchronous state change")
}

private func place(_ name: String, latitude: Double) -> PlaceSuggestion {
    PlaceSuggestion(name: name, coordinate: Coordinate(latitude: latitude, longitude: 13.4))
}

private func vehicle(id: VehicleProfileID = VehicleProfileID()) -> VehicleProfile {
    ReferenceVehicleCatalog.defaultProfile(id: id)
}
