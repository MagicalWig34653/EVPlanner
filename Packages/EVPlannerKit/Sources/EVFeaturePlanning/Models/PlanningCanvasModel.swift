import Foundation
import Observation
import EVApplication
import EVCore
import EVDomain

public enum PlanningFailure: Sendable, Equatable {
    case directionsNoRouteFound
    case directionsLocationNotRoutable
    case directionsRateLimited
    case directionsTransportFailure(String)
    case directionsProviderFailure(String)
    case directionsInvalidRequest(String)
    case directionsInvalidResponse(String)
    case placeSearchInvalidRequest(String)
    case placeSearchNoResults
    case placeSearchRateLimited
    case placeSearchTransportFailure(String)
    case placeSearchProviderFailure(String)
    case placeSearchInvalidResponse(String)
    case planTripVehicleProfileNotFound
    case planTripNoRouteFound
    case chargingStationsUnavailable
    case alternativeHasNoChargingPlan
    case vehicleProfilesUnavailable(String)
    case unexpected(String)

    public init(_ error: DirectionsError) {
        switch error {
        case .noRouteFound:
            self = .directionsNoRouteFound
        case .locationNotRoutable:
            self = .directionsLocationNotRoutable
        case .rateLimited:
            self = .directionsRateLimited
        case let .transportFailure(detail):
            self = .directionsTransportFailure(detail)
        case let .providerFailure(detail):
            self = .directionsProviderFailure(detail)
        case let .invalidRequest(detail):
            self = .directionsInvalidRequest(detail)
        case let .invalidResponse(detail):
            self = .directionsInvalidResponse(detail)
        }
    }

    public init(_ error: PlaceSearchError) {
        switch error {
        case let .invalidRequest(detail):
            self = .placeSearchInvalidRequest(detail)
        case .noResults:
            self = .placeSearchNoResults
        case .rateLimited:
            self = .placeSearchRateLimited
        case let .transportFailure(detail):
            self = .placeSearchTransportFailure(detail)
        case let .providerFailure(detail):
            self = .placeSearchProviderFailure(detail)
        case let .invalidResponse(detail):
            self = .placeSearchInvalidResponse(detail)
        }
    }

    public init(_ error: PlanTripUseCase.PlanTripError) {
        switch error {
        case .vehicleProfileNotFound:
            self = .planTripVehicleProfileNotFound
        case .noRouteFound:
            self = .planTripNoRouteFound
        }
    }

    public var message: String {
        switch self {
        case .directionsNoRouteFound:
            String(localized: "failure.directions.noRoute", bundle: .module)
        case .directionsLocationNotRoutable:
            String(localized: "failure.directions.notRoutable", bundle: .module)
        case .directionsRateLimited:
            String(localized: "failure.directions.rateLimited", bundle: .module)
        case let .directionsTransportFailure(detail):
            Self.message(prefix: String(localized: "failure.directions.transport", bundle: .module), detail: detail)
        case let .directionsProviderFailure(detail):
            Self.message(prefix: String(localized: "failure.directions.provider", bundle: .module), detail: detail)
        case let .directionsInvalidRequest(detail):
            Self.message(prefix: String(localized: "failure.directions.invalidRequest", bundle: .module), detail: detail)
        case let .directionsInvalidResponse(detail):
            Self.message(prefix: String(localized: "failure.directions.invalidResponse", bundle: .module), detail: detail)
        case let .placeSearchInvalidRequest(detail):
            Self.message(prefix: String(localized: "failure.search.invalidRequest", bundle: .module), detail: detail)
        case .placeSearchNoResults:
            String(localized: "failure.search.noResults", bundle: .module)
        case .placeSearchRateLimited:
            String(localized: "failure.search.rateLimited", bundle: .module)
        case let .placeSearchTransportFailure(detail):
            Self.message(prefix: String(localized: "failure.search.transport", bundle: .module), detail: detail)
        case let .placeSearchProviderFailure(detail):
            Self.message(prefix: String(localized: "failure.search.provider", bundle: .module), detail: detail)
        case let .placeSearchInvalidResponse(detail):
            Self.message(prefix: String(localized: "failure.search.invalidResponse", bundle: .module), detail: detail)
        case .planTripVehicleProfileNotFound:
            String(localized: "failure.planTrip.vehicleNotFound", bundle: .module)
        case .planTripNoRouteFound:
            String(localized: "failure.planTrip.noRoute", bundle: .module)
        case .alternativeHasNoChargingPlan:
            String(localized: "failure.alternative.noChargingPlan", bundle: .module)
        case .chargingStationsUnavailable:
            String(localized: "failure.chargingStations", bundle: .module)
        case let .vehicleProfilesUnavailable(detail):
            Self.message(prefix: String(localized: "failure.vehicle.unavailable", bundle: .module), detail: detail)
        case let .unexpected(detail):
            Self.message(prefix: String(localized: "failure.unexpected", bundle: .module), detail: detail)
        }
    }

    private static func message(prefix: String, detail: String) -> String {
        let trimmedDetail = detail.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedDetail.isEmpty ? prefix : "\(prefix) \(trimmedDetail)"
    }
}

/// State and actions for the planning canvas: place search, the chosen places
/// and the chosen car. Routes and plans belong to `RouteComparisonModel`.
///
/// Origin and destination search are independent of each other (separate
/// tasks/generations), so searching one field can never cancel or race the
/// other.
@MainActor
@Observable
public final class PlanningCanvasModel {
    public enum SearchState: Sendable, Equatable {
        case idle
        case searching
        case failed(PlanningFailure)
    }

    public enum SearchTarget: Sendable {
        case origin
        case destination
    }

    public var originQuery = ""
    public private(set) var originResults: [PlaceSuggestion] = []
    public private(set) var originSearchState: SearchState = .idle
    public var selectedOrigin: PlaceSuggestion?
    public var destinationQuery = ""
    public private(set) var destinationResults: [PlaceSuggestion] = []
    public private(set) var destinationSearchState: SearchState = .idle
    public var selectedDestination: PlaceSuggestion?
    public private(set) var vehicleProfiles: [VehicleProfile] = []
    public var selectedVehicleID: VehicleProfileID?
    public var startingStateOfCharge = StateOfCharge(percentage: 80)
    public private(set) var vehicleProfilesFailure: PlanningFailure?

    private let searchPlaces: SearchPlacesUseCase
    private let vehicleProfileRepository: VehicleProfileRepository
    @ObservationIgnored private var originSearchTask: Task<Void, Never>?
    @ObservationIgnored private var destinationSearchTask: Task<Void, Never>?
    @ObservationIgnored private var originSearchGeneration = 0
    @ObservationIgnored private var destinationSearchGeneration = 0
    public init(
        searchPlaces: SearchPlacesUseCase,
        vehicleProfiles: VehicleProfileRepository
    ) {
        self.searchPlaces = searchPlaces
        self.vehicleProfileRepository = vehicleProfiles
    }

    /// Internal fixture initializer used by this module's previews so every
    /// visual state is deterministic without exposing production mutation APIs.
    init(
        searchPlaces: SearchPlacesUseCase,
        vehicleProfiles repository: VehicleProfileRepository,
        previewVehicleProfiles: [VehicleProfile],
        selectedOrigin: PlaceSuggestion? = nil,
        selectedDestination: PlaceSuggestion? = nil,
        selectedVehicleID: VehicleProfileID? = nil
    ) {
        self.searchPlaces = searchPlaces
        self.vehicleProfileRepository = repository
        self.vehicleProfiles = previewVehicleProfiles
        self.selectedOrigin = selectedOrigin
        self.originQuery = selectedOrigin?.name ?? ""
        self.selectedDestination = selectedDestination
        self.destinationQuery = selectedDestination?.name ?? ""
        self.selectedVehicleID = selectedVehicleID
    }

    public func onAppear() async {
        do {
            let profiles = try await vehicleProfileRepository.fetchAll()
            vehicleProfiles = profiles
            vehicleProfilesFailure = nil
            if selectedVehicleID == nil || !profiles.contains(where: { $0.id == selectedVehicleID }) {
                selectedVehicleID = profiles.first?.id
            }
        } catch is CancellationError {
            return
        } catch {
            vehicleProfilesFailure = .vehicleProfilesUnavailable(error.localizedDescription)
        }
    }

    /// Takes over a car list or choice changed in the profile.
    public func apply(vehicleProfiles: [VehicleProfile], selectedVehicleID: VehicleProfileID?) {
        self.vehicleProfiles = vehicleProfiles
        self.selectedVehicleID = selectedVehicleID
    }

    public func searchOrigin() {
        startSearch(query: originQuery, target: .origin)
    }

    public func searchDestination() {
        startSearch(query: destinationQuery, target: .destination)
    }

    /// Cancels the given field's in-flight search, if any. Bumps that
    /// field's generation counter even though the task is also cancelled:
    /// Swift task cancellation is cooperative, so a port that ignores
    /// cancellation, already finished, or itself catches `CancellationError`
    /// could otherwise still land its result past this call (Codex review,
    /// Slice 5: "Explicit cancellation does not invalidate an in-flight
    /// generation").
    public func cancelSearch(_ target: SearchTarget) {
        switch target {
        case .origin:
            originSearchTask?.cancel()
            originSearchGeneration += 1
            if originSearchState == .searching { originSearchState = .idle }
        case .destination:
            destinationSearchTask?.cancel()
            destinationSearchGeneration += 1
            if destinationSearchState == .searching { destinationSearchState = .idle }
        }
    }

    private func startSearch(query: String, target: SearchTarget) {
        switch target {
        case .origin:
            originSearchTask?.cancel()
            originSearchGeneration += 1
            let generation = originSearchGeneration
            originSearchState = .searching
            originSearchTask = Task { [weak self] in
                guard let self else { return }
                do {
                    let results = try await searchPlaces.search(query: query)
                    guard generation == originSearchGeneration else { return }
                    originResults = results
                    originSearchState = .idle
                } catch is CancellationError {
                    guard generation == originSearchGeneration else { return }
                    originSearchState = .idle
                } catch let error as PlaceSearchError {
                    guard generation == originSearchGeneration else { return }
                    originSearchState = .failed(PlanningFailure(error))
                } catch {
                    guard generation == originSearchGeneration else { return }
                    originSearchState = .failed(.unexpected(error.localizedDescription))
                }
            }
        case .destination:
            destinationSearchTask?.cancel()
            destinationSearchGeneration += 1
            let generation = destinationSearchGeneration
            destinationSearchState = .searching
            destinationSearchTask = Task { [weak self] in
                guard let self else { return }
                do {
                    let results = try await searchPlaces.search(query: query)
                    guard generation == destinationSearchGeneration else { return }
                    destinationResults = results
                    destinationSearchState = .idle
                } catch is CancellationError {
                    guard generation == destinationSearchGeneration else { return }
                    destinationSearchState = .idle
                } catch let error as PlaceSearchError {
                    guard generation == destinationSearchGeneration else { return }
                    destinationSearchState = .failed(PlanningFailure(error))
                } catch {
                    guard generation == destinationSearchGeneration else { return }
                    destinationSearchState = .failed(.unexpected(error.localizedDescription))
                }
            }
        }
    }
}
