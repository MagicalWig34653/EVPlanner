import EVApplication
import EVCore
import EVDomain
import Foundation
import Testing
@testable import EVFeaturePlanning

@Suite("ChargingStationsModel")
@MainActor
struct ChargingStationsModelTests {
    private let coordinate = Coordinate(latitude: 52.52, longitude: 13.4)
    private let radius = Distance.kilometers(10)

    @Test func successfulSearchTransitionsFromIdleThroughLoadingToLoaded() async {
        let station = station(upstreamID: "success")
        let port = FakeChargingStationPort(result: .success([station]))
        let model = makeModel(port: port)

        #expect(model.state == .idle)
        model.search(near: coordinate, radius: radius, connectors: [.ccs])
        #expect(model.state == .loading)
        await waitUntil { if case .loaded = model.state { true } else { false } }

        guard case let .loaded(result) = model.state else {
            Issue.record("Expected loaded state")
            return
        }
        #expect(result.map(\.station) == [station])
        #expect(await port.calls == [.init(coordinate: coordinate, radius: radius, connectors: [.ccs])])
    }

    @Test func typedErrorsProduceDistinctNonemptyMessages() async {
        let missingKeyModel = makeModel(port: FakeChargingStationPort(result: .failure(ChargingStationError.missingAPIKey)))
        missingKeyModel.search(near: coordinate, radius: radius, connectors: [.ccs])
        await waitUntil { if case .failed = missingKeyModel.state { true } else { false } }

        let rateLimitedModel = makeModel(port: FakeChargingStationPort(result: .failure(ChargingStationError.rateLimited)))
        rateLimitedModel.search(near: coordinate, radius: radius, connectors: [.ccs])
        await waitUntil { if case .failed = rateLimitedModel.state { true } else { false } }

        guard case let .failed(missingKeyMessage) = missingKeyModel.state,
              case let .failed(rateLimitedMessage) = rateLimitedModel.state else {
            Issue.record("Expected failed states")
            return
        }
        #expect(!missingKeyMessage.isEmpty)
        #expect(!rateLimitedMessage.isEmpty)
        #expect(missingKeyMessage != rateLimitedMessage)
    }

    @Test func secondSearchSupersedesUncancellableFirstSearch() async {
        let staleStation = station(upstreamID: "stale")
        let currentStation = station(upstreamID: "current")
        let port = FakeChargingStationPort(behavior: .uncancellable)
        let model = makeModel(port: port)

        model.search(near: coordinate, radius: radius, connectors: [.ccs])
        await waitUntil { await port.calls.count == 1 }
        await port.setBehavior(.result(.success([currentStation])))

        let secondCoordinate = Coordinate(latitude: 48.14, longitude: 11.58)
        model.search(near: secondCoordinate, radius: radius, connectors: [.ccs])
        await waitUntil { if case .loaded = model.state { true } else { false } }
        guard case let .loaded(currentResult) = model.state else {
            Issue.record("Expected second search result")
            return
        }
        #expect(currentResult.map(\.station) == [currentStation])

        // The first operation ignores cancellation and completes only here.
        // Its distinguishable result proves the model's generation guard,
        // rather than cooperative cancellation, preserves the newer state.
        await port.resumeUncancellable(with: .success([staleStation]))
        for _ in 0..<50 { await Task.yield() }
        guard case let .loaded(finalResult) = model.state else {
            Issue.record("Expected loaded state to remain")
            return
        }
        #expect(finalResult.map(\.station) == [currentStation])
    }

    @Test func selectionAndClearingAreDeterministic() throws {
        let model = makeModel(port: FakeChargingStationPort(result: .success([])))
        let disclosed = try DisclosedChargingStation(station: station(), fetchedAt: .distantPast, asOf: .distantPast)

        #expect(model.selectedStation == nil)
        model.select(disclosed)
        #expect(model.selectedStation == disclosed)
        model.clearSelection()
        #expect(model.selectedStation == nil)
    }

    @Test func pricesPopulateAfterStationsBecomeLoaded() async {
        let result = station(upstreamID: "priced")
        let tariff = PersonalTariff(
            id: PersonalTariffID(), organization: result.operatorIdentity, countryScope: nil,
            components: TariffComponents(energyRate: Money(minorUnits: 55, currency: CurrencyCode(raw: "EUR")), sessionFee: Money(minorUnits: 0, currency: CurrencyCode(raw: "EUR")), blockingFee: nil),
            validity: nil, priority: 0
        )
        let port = FakeChargingStationPort(result: .success([result]))
        let model = ChargingStationsModel(
            findNearbyStations: FindNearbyChargingStationsUseCase(stationPort: port, cache: FakeChargingStationCache(), clock: FakeChargingClock(now: Date(timeIntervalSince1970: 1_800_000_000))),
            resolveStationPrices: ResolveStationPricesUseCase(personalTariffs: TestTariffRepository(tariffs: [tariff]))
        )

        model.search(near: coordinate, radius: radius, connectors: [.ccs])
        await waitUntil { model.prices[result.id]?.amount != nil }

        #expect(model.prices[result.id]?.amount == Money(minorUnits: 55, currency: CurrencyCode(raw: "EUR")))
    }

    private func makeModel(port: FakeChargingStationPort) -> ChargingStationsModel {
        ChargingStationsModel(findNearbyStations: FindNearbyChargingStationsUseCase(
            stationPort: port,
            cache: FakeChargingStationCache(),
            clock: FakeChargingClock(now: Date(timeIntervalSince1970: 1_800_000_000))
        ))
    }

    private func station(upstreamID: String = "ge-1") -> ChargingStation {
        let source = ChargingDataObservation.SourceID(raw: "goingelectric")
        return ChargingStation(
            id: ChargingSiteID(),
            coordinate: coordinate,
            operatorIdentity: OrganizationIdentity(id: "operator", displayName: "Operator", role: .chargePointOperator),
            connectors: [ConnectorCapability(connectorType: .ccs, maxPower: .kilowatts(150))],
            accessRestriction: .publicAccess,
            observations: [.init(source: source, upstreamStationID: upstreamID, fetchedAt: .distantPast, freshness: .fresh, detailURL: nil)],
            identity: ChargingSiteIdentity(confidence: .singleSource, mergedFrom: [source])
        )
    }
}

private struct TestTariffRepository: PersonalTariffRepository {
    let tariffs: [PersonalTariff]
    func save(_ tariff: PersonalTariff) async throws {}
    func fetch(id: PersonalTariffID) async throws -> PersonalTariff? { tariffs.first { $0.id == id } }
    func fetchAll() async throws -> [PersonalTariff] { tariffs }
    func delete(id: PersonalTariffID) async throws {}
}

@MainActor
private func waitUntil(_ condition: @escaping @MainActor () async -> Bool) async {
    for _ in 0..<1_000 {
        if await condition() { return }
        await Task.yield()
    }
    Issue.record("Timed out waiting for asynchronous state change")
}
