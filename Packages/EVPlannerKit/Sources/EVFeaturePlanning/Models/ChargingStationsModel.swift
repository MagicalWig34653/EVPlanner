import Foundation
import Observation
import EVApplication
import EVCore
import EVDomain

@MainActor
@Observable
public final class ChargingStationsModel {
    public enum State: Sendable, Equatable {
        case idle
        case loading
        case loaded([DisclosedChargingStation])
        case failed(String)
    }

    public private(set) var state: State = .idle
    public private(set) var selectedStation: DisclosedChargingStation?
    public private(set) var prices: [ChargingSiteID: EffectivePrice] = [:]

    private let findNearbyStations: FindNearbyChargingStationsUseCase
    private let resolveStationPrices: ResolveStationPricesUseCase
    @ObservationIgnored private var searchTask: Task<Void, Never>?
    @ObservationIgnored private var priceTask: Task<Void, Never>?
    @ObservationIgnored private var searchGeneration = 0
    @ObservationIgnored private var searchPriorState: State = .idle

    public init(findNearbyStations: FindNearbyChargingStationsUseCase, resolveStationPrices: ResolveStationPricesUseCase = ResolveStationPricesUseCase(personalTariffs: EmptyPersonalTariffRepository())) {
        self.findNearbyStations = findNearbyStations
        self.resolveStationPrices = resolveStationPrices
    }

    /// Internal fixture initializer keeps previews deterministic without
    /// exposing production state mutation.
    init(findNearbyStations: FindNearbyChargingStationsUseCase, resolveStationPrices: ResolveStationPricesUseCase = ResolveStationPricesUseCase(personalTariffs: EmptyPersonalTariffRepository()), previewState: State) {
        self.findNearbyStations = findNearbyStations
        self.resolveStationPrices = resolveStationPrices
        self.state = previewState
    }

    public func search(
        near coordinate: Coordinate,
        radius: Distance,
        connectors: [ConnectorType]
    ) {
        searchTask?.cancel()
        priceTask?.cancel()
        searchGeneration += 1
        let generation = searchGeneration
        let priorState = stableState(before: state)
        searchPriorState = priorState
        state = .loading
        prices = [:]

        searchTask = Task { [weak self] in
            guard let self else { return }
            do {
                let stations = try await findNearbyStations.stations(
                    nearby: coordinate,
                    radius: radius,
                    connectors: connectors
                )
                guard generation == searchGeneration else { return }
                state = .loaded(stations)
                // Tracked and explicitly cancelled by the next `search()`
                // call, not just generation-guarded - an unstructured `Task`
                // is not implicitly cancelled by cancelling the outer task
                // that spawned it (review finding: a superseded search's
                // price fetch kept running to completion, harmlessly but
                // wastefully, since the generation guard already discarded
                // its result).
                priceTask = Task { [weak self] in
                    guard let self else { return }
                    do {
                        let resolved = try await resolveStationPrices.prices(for: stations.map(\.station), country: nil, asOf: .now)
                        guard generation == searchGeneration else { return }
                        prices = resolved
                    } catch {
                        guard generation == searchGeneration else { return }
                        prices = [:]
                    }
                }
            } catch is CancellationError {
                guard generation == searchGeneration else { return }
                state = priorState
            } catch let error as ChargingStationError {
                guard generation == searchGeneration else { return }
                state = .failed(Self.message(for: error))
            } catch {
                guard generation == searchGeneration else { return }
                state = .failed(String(localized: "failure.charging.unexpected", bundle: .module))
            }
        }
    }

    public func select(_ station: DisclosedChargingStation) {
        selectedStation = station
    }

    public func clearSelection() {
        selectedStation = nil
    }

    private func stableState(before state: State) -> State {
        switch state {
        case .loading:
            searchPriorState
        case .idle, .loaded, .failed:
            state
        }
    }

    private static func message(for error: ChargingStationError) -> String {
        switch error {
        case .missingAPIKey:
            String(localized: "failure.charging.missingAPIKey", bundle: .module)
        case .invalidRequest:
            String(localized: "failure.charging.invalidRequest", bundle: .module)
        case .rateLimited:
            String(localized: "failure.charging.rateLimited", bundle: .module)
        case .transportFailure:
            String(localized: "failure.charging.transport", bundle: .module)
        case .providerFailure:
            String(localized: "failure.charging.provider", bundle: .module)
        case .malformedResponse:
            String(localized: "failure.charging.malformedResponse", bundle: .module)
        case .credentialRejected:
            String(localized: "failure.charging.credentialRejected", bundle: .module)
        case .credentialRevoked:
            String(localized: "failure.charging.credentialRevoked", bundle: .module)
        }
    }
}

public struct EmptyPersonalTariffRepository: PersonalTariffRepository {
    public init() {}
    public func save(_ tariff: PersonalTariff) async throws {}
    public func fetch(id: PersonalTariffID) async throws -> PersonalTariff? { nil }
    public func fetchAll() async throws -> [PersonalTariff] { [] }
    public func delete(id: PersonalTariffID) async throws {}
}
