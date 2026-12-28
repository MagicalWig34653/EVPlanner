import Foundation
import EVCore
import EVDomain
import EVApplication

/// Deterministic fixture data for this module's `#Preview`s. The use-case
/// dependencies below are never actually invoked by a static preview — they
/// only need to satisfy `ActiveTripModel`'s internal preview initializer's
/// types, mirroring the fixture set the now-deleted `ActiveTripPreviews.swift`
/// used.
enum TripFixtures {
    static let berlin = Coordinate(latitude: 52.52, longitude: 13.405)

    static let vehicleID = VehicleProfileID()

    static let trip: ActiveTrip = try! ActiveTrip(
        id: ActiveTripID(),
        tripPlanID: TripPlanID(),
        revisionID: TripPlanRevisionID(),
        state: .driving(legIndex: 0),
        totalLegCount: 2,
        pendingRevisionID: nil
    )

    static let progress = NavigationProgress(
        currentCoordinate: berlin,
        distanceRemaining: .kilometers(184),
        estimatedTimeRemaining: .seconds(6_300),
        currentStateOfCharge: StateOfCharge(percentage: 47),
        updatedAt: Date(timeIntervalSince1970: 1_800_000_000)
    )

    @MainActor
    static func activeTripModel(previewState: ActiveTripModel.State) -> ActiveTripModel {
        let session = ActiveTripSession()
        return ActiveTripModel(
            session: session,
            startNavigation: StartNavigationUseCase(tripPlans: PreviewTripPlanRepository(), transitions: PreviewTransitions(), session: session),
            recordCheckpoint: RecordCheckpointUseCase(tripPlans: PreviewTripPlanRepository(), transitions: PreviewTransitions(), session: session),
            resumeActiveTrip: ResumeActiveTripUseCase(tripPlans: PreviewTripPlanRepository(), activeTrips: PreviewActiveTripRepository(), session: session),
            replanFromCheckpoint: ReplanFromCheckpointUseCase(
                transitions: PreviewTransitions(),
                tripPlans: PreviewTripPlanRepository(),
                planTrip: PlanTripUseCase(
                    directions: PreviewDirectionsPort(),
                    vehicleProfiles: PreviewVehicleProfileRepository(),
                    corridorCandidates: FindChargingStopCandidatesInCorridorUseCase(stationPort: PreviewChargingStationPort(), reverseGeocoding: PreviewReverseGeocodingPort()),
                    personalTariffs: PreviewPersonalTariffRepository(),
                    countryChargingPolicies: PreviewCountryChargingPolicyRepository()
                ),
                session: session
            ),
            previewState: previewState
        )
    }
}

private struct PreviewTripPlanRepository: TripPlanRepository {
    func savePlan(_ plan: TripPlan) async throws {}
    func fetchPlan(id: TripPlanID) async throws -> TripPlan? { nil }
    func fetchAllPlans() async throws -> [TripPlan] { [] }
    func deletePlan(id: TripPlanID) async throws {}
    func appendRevision(_ revision: TripPlanRevision) async throws {}
    func fetchRevision(id: TripPlanRevisionID) async throws -> TripPlanRevision? { nil }
    func fetchRevisions(forPlan planID: TripPlanID) async throws -> [TripPlanRevision] { [] }
}

private struct PreviewActiveTripRepository: ActiveTripRepository {
    func save(_ trip: ActiveTrip) async throws {}
    func fetch(id: ActiveTripID) async throws -> ActiveTrip? { nil }
    func fetchActiveTrip(forPlan planID: TripPlanID) async throws -> ActiveTrip? { nil }
    func delete(id: ActiveTripID) async throws {}
}

private struct PreviewTransitions: ActiveTripTransitionRecording {
    func recordTransition(_ trip: ActiveTrip, checkpoint: TripCheckpoint, expectingPrevious: ActiveTrip?) async throws {}
}

private struct PreviewDirectionsPort: DirectionsPort {
    func route(for request: RouteRequest) async throws -> [RouteCandidate] { [] }
}

private struct PreviewVehicleProfileRepository: VehicleProfileRepository {
    func save(_ profile: VehicleProfile) async throws {}
    func fetch(id: VehicleProfileID) async throws -> VehicleProfile? { nil }
    func fetchAll() async throws -> [VehicleProfile] { [] }
    func delete(id: VehicleProfileID) async throws {}
}

private struct PreviewChargingStationPort: ChargingStationPort {
    func stations(inCorridor corridor: RouteCorridor, connectors: [ConnectorType]) async throws -> [ChargingStation] { [] }
    func stations(nearby coordinate: Coordinate, radius: Distance, connectors: [ConnectorType]) async throws -> [ChargingStation] { [] }
    func station(id upstreamID: String) async throws -> ChargingStation? { nil }
}

private struct PreviewReverseGeocodingPort: ReverseGeocodingPort {
    func countryCode(at coordinate: Coordinate) async throws -> ISOCountryCode? { nil }
}

private struct PreviewPersonalTariffRepository: PersonalTariffRepository {
    func save(_ tariff: PersonalTariff) async throws {}
    func fetch(id: PersonalTariffID) async throws -> PersonalTariff? { nil }
    func fetchAll() async throws -> [PersonalTariff] { [] }
    func delete(id: PersonalTariffID) async throws {}
}

private struct PreviewCountryChargingPolicyRepository: CountryChargingPolicyRepository {
    func save(_ policy: CountryChargingPolicy) async throws {}
    func fetch(id: CountryChargingPolicyID) async throws -> CountryChargingPolicy? { nil }
    func fetchAll() async throws -> [CountryChargingPolicy] { [] }
    func delete(id: CountryChargingPolicyID) async throws {}
}
