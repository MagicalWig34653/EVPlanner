import EVCore
import Foundation
import Testing
@testable import EVDomain

@Suite("Stop optimizer")
struct StopOptimizerTests {
    @Test func profilesAreNamedAndTimeFocusedProfilesAvoidNaiveEveryStopPath() {
        let fixture = fixture()
        let profiles: [OptimizationProfile] = [.fastest, .cheapest, .balanced, .fewestStops]
        let results = profiles.map {
            StopOptimizer.optimize(route: fixture.route, candidateStations: fixture.stations, vehicle: ReferenceVehicles.compact, constraint: fixture.constraint, startSoC: fixture.startSoC, profile: $0)
        }

        for (profile, result) in zip(profiles, results) {
            #expect(!result.infeasible)
            #expect(result.facts.contains { $0.statement.contains(profile.id) && $0.statement.contains("v\(profile.version)") })
            #expect(result.plan.allSatisfy { $0.station.identity.confidence != .uncertain })
        }

        // Amenity fit remains outside the optimizer until Slice 12, while
        // dedicated tests below prove the real Slice 9 price/provider inputs.
        #expect(results[0].plan.count < fixture.stations.count)
        #expect(results[3].plan.count < fixture.stations.count)
    }

    @Test func cheapestSelectsLowerResolvedPriceWhenCandidatesAreOtherwiseEqual() {
        let base = equalCandidateFixture()
        let expensive = base.stations[0]
        let cheaper = base.stations[1]
        let prices = [
            expensive.id: effectivePrice(minorUnits: 4_000),
            cheaper.id: effectivePrice(minorUnits: 500),
        ]

        let result = StopOptimizer.optimize(
            route: base.route,
            candidateStations: base.stations,
            vehicle: ReferenceVehicles.compact,
            constraint: base.constraint,
            startSoC: base.startSoC,
            profile: .cheapest,
            effectivePrices: prices
        )

        #expect(!result.infeasible)
        #expect(result.plan.map(\.station.id) == [cheaper.id])
        #expect(result.plan.first?.effectivePrice == prices[cheaper.id])
    }

    /// The direct proof for the Codex-review-found cross-currency defect: a
    /// candidate priced in a different currency than the trip's reference
    /// currency must never be compared as a raw number against it. Before
    /// the fix, CHF 10 (minor units 1_000) directly out-competed EUR 45
    /// (minor units 4_500) purely because 1_000 < 4_500, even though CHF and
    /// EUR are not interchangeable without an exchange rate this app does
    /// not have. A genuinely cheap, same-currency price (well below the
    /// neutral-uncertain midpoint every cross-currency candidate falls back
    /// to) must still win outright — proving the fix does not just avoid a
    /// bad comparison, it also does not bury real, cheaper, in-currency data
    /// behind an artificial neutral value.
    @Test func differentCurrencyPriceIsNeverComparedNumericallyAgainstTheReferenceCurrency() {
        let base = equalCandidateFixture()
        let cheapInEuro = base.stations[0]
        let cheapNumberButSwissFrancs = base.stations[1]
        let prices = [
            cheapInEuro.id: effectivePrice(minorUnits: 500, currency: "EUR"),
            cheapNumberButSwissFrancs.id: effectivePrice(minorUnits: 100, currency: "CHF"),
        ]

        let result = StopOptimizer.optimize(
            route: base.route,
            candidateStations: base.stations,
            vehicle: ReferenceVehicles.compact,
            constraint: base.constraint,
            startSoC: base.startSoC,
            profile: .cheapest,
            effectivePrices: prices
        )

        #expect(!result.infeasible)
        // The reference currency is established from the first candidate
        // along the route (EUR 5.00, a normalized cost well below the 0.5
        // neutral fallback); the CHF-priced station's much smaller raw
        // number must not out-compete it just because 100 < 500.
        #expect(result.plan.map(\.station.id) == [cheapInEuro.id])
    }

    @Test func preferredProviderIsFavoredWhenCandidatesAreOtherwiseEqual() {
        let base = equalCandidateFixture()
        let preferred = base.stations[1]
        let policy = CountryChargingPolicy(
            id: CountryChargingPolicyID(),
            country: ISOCountryCode(raw: "DE"),
            preferred: [ProviderPreference(organization: preferred.operatorIdentity, role: .chargePointOperator, weight: 1)],
            allowed: [],
            excluded: [],
            roamingConstraint: nil,
            rankingWeight: 1,
            fallbackBehavior: .permissive
        )

        let result = StopOptimizer.optimize(
            route: base.route,
            candidateStations: base.stations,
            vehicle: ReferenceVehicles.compact,
            constraint: base.constraint,
            startSoC: base.startSoC,
            profile: .balanced,
            countryPolicies: [preferred.id: policy]
        )

        #expect(!result.infeasible)
        #expect(result.plan.map(\.station.id) == [preferred.id])
    }

    @Test func fullyUnresolvedPriceRemainsSelectableAndIsFrozenAsUnavailable() {
        let base = equalCandidateFixture(stationCount: 1)
        let result = StopOptimizer.optimize(
            route: base.route,
            candidateStations: base.stations,
            vehicle: ReferenceVehicles.compact,
            constraint: base.constraint,
            startSoC: base.startSoC,
            profile: .cheapest
        )

        #expect(!result.infeasible)
        #expect(result.plan.count == 1)
        #expect(result.plan.first?.effectivePrice.amount == nil)
        #expect(result.plan.first?.effectivePrice.range == nil)
        #expect(result.plan.first?.effectivePrice.explanation.appliedRule == "price-unavailable")
    }

    @Test func uncertainOnlyReachabilityIsInfeasibleAndNeverSelectsPhantom() {
        let base = fixture(confidences: [.uncertain])
        let result = StopOptimizer.optimize(route: base.route, candidateStations: base.stations, vehicle: ReferenceVehicles.compact, constraint: base.constraint, startSoC: base.startSoC, profile: .balanced)
        #expect(result.infeasible)
        #expect(result.plan.isEmpty)
        #expect(result.facts.contains { $0.statement.contains("uncertain-confidence") })
    }

    @Test func everySelectedStopExplanationIsInResultFacts() {
        let base = fixture()
        let result = StopOptimizer.optimize(route: base.route, candidateStations: base.stations, vehicle: ReferenceVehicles.compact, constraint: base.constraint, startSoC: base.startSoC, profile: .fastest)
        #expect(!result.plan.isEmpty)
        #expect(result.plan.allSatisfy { result.facts.contains($0.reasonSelected) })
    }

    @Test func reachableRouteNeedsNoStops() {
        let base = fixture(totalEnergyKilowattHours: 10, startSoC: 80)
        let result = StopOptimizer.optimize(route: base.route, candidateStations: base.stations, vehicle: ReferenceVehicles.compact, constraint: base.constraint, startSoC: base.startSoC, profile: .balanced)
        #expect(!result.infeasible)
        #expect(result.plan.isEmpty)
    }

    /// A single early station (no second stop anywhere on the route) plus a
    /// very high total energy demand: even charging to 80% at that one
    /// station leaves nowhere near enough range to cover the long final leg
    /// with no further charging opportunity - genuinely infeasible
    /// regardless of how correctly the search chains multiple stops
    /// together, unlike a fixture that's only "infeasible" because of a
    /// single-hop-only search bug (Codex review, Slice 8: this fixture
    /// previously used 3 evenly spaced stations and a moderate energy
    /// demand that a *correct* multi-stop search can actually complete;
    /// that made this test pass for the wrong reason before the fix and
    /// fail after it).
    @Test func noSequenceAtAllHasDistinctReason() {
        let base = fixture(totalEnergyKilowattHours: 200, confidences: [.verified])
        let result = StopOptimizer.optimize(route: base.route, candidateStations: base.stations, vehicle: ReferenceVehicles.compact, constraint: base.constraint, startSoC: base.startSoC, profile: .balanced)
        #expect(result.infeasible)
        #expect(result.facts.contains { $0.statement.contains("at all") })
        #expect(!result.facts.contains { $0.statement.contains("uncertain-confidence") })
    }

    /// The direct proof for the Codex-review-found multi-stop defect: a
    /// route needing two sequential charging stops to complete (no single
    /// stop's reachable range covers the whole trip), where the second
    /// stop is only reachable after charging at the first. Before the fix,
    /// every multi-stop transition incorrectly re-consumed energy for the
    /// whole 0→candidate span instead of only the span actually driven
    /// since the last stop, which made this fixture wrongly infeasible.
    @Test func twoSequentialStopsAreBothSelectedWhenNeitherAloneSuffices() {
        // With the compact reference vehicle's 40 kWh battery, this fixture's
        // energy distribution, and a 10% reserve: reaching station 2
        // (longitude 1.2) directly from a 40% start SoC would leave exactly
        // 0% - infeasible - so a stop before it is mandatory. Charging to
        // the optimizer's fixed 80% target (not 100% - the search never
        // charges further than that, see `targetDepartureSoC`) at ONLY
        // station 0 or ONLY station 1 and then driving straight to the
        // destination also lands below the reserve (verified by hand: both
        // single-stop paths finish under 10%). A correct multi-stop search
        // must therefore chain two stops together; the pre-fix bug
        // (re-consuming energy for the whole 0→candidate span on every
        // transition) made this fixture wrongly infeasible.
        let base = fixture(totalEnergyKilowattHours: 40, startSoC: 40)
        let result = StopOptimizer.optimize(route: base.route, candidateStations: base.stations, vehicle: ReferenceVehicles.compact, constraint: base.constraint, startSoC: base.startSoC, profile: .balanced)

        #expect(!result.infeasible)
        #expect(result.plan.count == 2, "Neither zero nor one stop can cover this fixture's total energy demand")
        guard result.plan.count == 2 else { return }
        #expect(
            result.plan[1].arrivalSoC.percentage >= base.constraint.reserve.percentage,
            "The second stop's arrival must still respect the reserve"
        )
    }

    @Test func chargingTimeUsesTheLimitOfThePlugActuallyUsed() throws {
        let base = fixture()
        let acOnly = base.stations.map { station in
            ChargingStation(
                id: station.id,
                coordinate: station.coordinate,
                operatorIdentity: station.operatorIdentity,
                connectors: [ConnectorCapability(connectorType: .type2, maxPower: .kilowatts(43))],
                observations: station.observations,
                identity: station.identity
            )
        }
        let vehicle = VehicleProfile(id: VehicleProfileID(), specification: VehicleSpecification(
            name: "AC", usableBatteryCapacity: .kilowattHours(40), consumption: EnergyRate(wattHoursPerKilometer: 160),
            dcChargeLimit: .kilowatts(100), acChargeLimit: .kilowatts(11), connectors: [.ccs, .type2]
        ))

        let result = StopOptimizer.optimize(route: base.route, candidateStations: acOnly, vehicle: vehicle, constraint: base.constraint, startSoC: base.startSoC, profile: .balanced)

        let stop = try #require(result.plan.first)
        let energy = Energy.corresponding(to: StateOfCharge(percentage: stop.departureSoC.percentage - stop.arrivalSoC.percentage), ofCapacity: vehicle.usableBatteryCapacity)
        #expect(abs(stop.estimatedDuration.seconds - energy.wattHours / 11_000 * 3600) < 1)
    }

    @Test func aCorridorWithThousandsOfStationsIsPlannedInSeconds() {
        // A real long-distance corridor: MapKit-sized geometry and a station
        // every few hundred metres.
        let coordinates = (0...3_000).map { Coordinate(latitude: 0, longitude: Double($0) * 0.0018) }
        let segments = (0..<300).map { index in
            let polyline = Polyline(coordinates: Array(coordinates[(index * 10)...(index * 10 + 10)]))
            return RouteSegment(polyline: polyline, distance: polyline.geometricLength, expectedSpeed: .kilometersPerHour(100),
                                energyEstimate: EnergyEstimate(consumed: .kilowattHours(0.4), recuperated: .zero, confidenceNote: nil))
        }
        let route = RouteCandidate(polyline: Polyline(coordinates: coordinates), segments: segments, expectedTravelTime: .seconds(21_600), trafficAware: true)
        let stations = (0..<2_000).map { index in
            station(index: index, longitude: Double(index) * 0.0027, power: index.isMultiple(of: 7) ? 150 : 22, confidence: .singleSource)
        }

        let clock = ContinuousClock()
        var result: StopOptimizer.Result?
        let elapsed = clock.measure {
            result = StopOptimizer.optimize(route: route, candidateStations: stations, vehicle: ReferenceVehicles.compact, constraint: PlannerConstraint(reserve: .init(percentage: 10)), startSoC: .init(percentage: 80), profile: .balanced)
        }

        #expect(result?.infeasible == false)
        #expect(elapsed < .seconds(10))
    }

    @Test func thinningKeepsAStationWithoutAPriceThatTheSearchScoresCheapest() {
        let base = equalCandidateFixture(stationCount: 5)
        var prices = Dictionary(uniqueKeysWithValues: base.stations.map { ($0.id, effectivePrice(minorUnits: 4_000)) })
        prices[base.stations[1].id] = effectivePrice(minorUnits: 500)
        prices.removeValue(forKey: base.stations[2].id)

        let result = StopOptimizer.optimize(route: base.route, candidateStations: base.stations, vehicle: ReferenceVehicles.compact, constraint: base.constraint, startSoC: base.startSoC, profile: .cheapest, effectivePrices: prices)

        #expect(result.plan.map(\.station.id) == [base.stations[2].id])
    }

    @Test func thinningKeepsTheMostPreferredProviderOfASegment() {
        let base = equalCandidateFixture(stationCount: 5)
        let policy = CountryChargingPolicy(
            id: CountryChargingPolicyID(),
            country: ISOCountryCode(raw: "DE"),
            preferred: [
                ProviderPreference(organization: base.stations[1].operatorIdentity, role: .chargePointOperator, weight: 0.6),
                ProviderPreference(organization: base.stations[2].operatorIdentity, role: .chargePointOperator, weight: 1),
            ],
            allowed: [],
            excluded: [],
            roamingConstraint: nil,
            rankingWeight: 1,
            fallbackBehavior: .permissive
        )
        let policies = Dictionary(uniqueKeysWithValues: base.stations.map { ($0.id, policy) })
        let stations = base.stations.enumerated().map { index, station in
            ChargingStation(id: station.id, coordinate: station.coordinate,
                            operatorIdentity: OrganizationIdentity(id: "operator-\(index)", displayName: "Station", role: .chargePointOperator),
                            connectors: station.connectors, observations: station.observations, identity: station.identity)
        }

        let result = StopOptimizer.optimize(route: base.route, candidateStations: stations, vehicle: ReferenceVehicles.compact, constraint: base.constraint, startSoC: base.startSoC, profile: .balanced, countryPolicies: policies)

        #expect(result.plan.map(\.station.id) == [stations[2].id])
    }

    private struct Fixture {
        let route: RouteCandidate
        let stations: [ChargingStation]
        let constraint: PlannerConstraint
        let startSoC: StateOfCharge
    }

    private func equalCandidateFixture(stationCount: Int = 2) -> Fixture {
        let base = fixture(totalEnergyKilowattHours: 20, startSoC: 50)
        let stations = (0..<stationCount).map {
            station(index: $0, longitude: 0.8, power: 150, confidence: .verified)
        }
        return Fixture(route: base.route, stations: stations, constraint: base.constraint, startSoC: base.startSoC)
    }

    private func effectivePrice(minorUnits: Int, currency: String = "EUR") -> EffectivePrice {
        EffectivePrice(
            amount: Money(minorUnits: minorUnits, currency: CurrencyCode(raw: currency)),
            range: nil,
            source: .providerObservation,
            confidence: .verified,
            explanation: PlanExplanation.Fact(
                stage: .priceResolution,
                statement: "Fixture price",
                appliedRule: "fixture"
            )
        )
    }

    private func fixture(totalEnergyKilowattHours: Double = 20, startSoC: Double = 50, confidences: [DataConfidence] = [.verified, .singleSource, .verified]) -> Fixture {
        let coordinates = (0...3).map { Coordinate(latitude: 0, longitude: Double($0)) }
        let polyline = Polyline(coordinates: coordinates)
        let energyPerSegment = totalEnergyKilowattHours / 3
        let segments = (0..<3).map { index in
            let segmentPolyline = Polyline(coordinates: [coordinates[index], coordinates[index + 1]])
            return RouteSegment(
                polyline: segmentPolyline,
                distance: segmentPolyline.geometricLength,
                expectedSpeed: .kilometersPerHour(100),
                energyEstimate: EnergyEstimate(consumed: .kilowattHours(energyPerSegment), recuperated: .zero, confidenceNote: nil)
            )
        }
        let route = RouteCandidate(polyline: polyline, segments: segments, expectedTravelTime: .seconds(10_800), trafficAware: true)
        let longitudes = confidences.count == 1 ? [0.5] : [0.4, 0.8, 1.2]
        let powers = [50.0, 150, 75]
        let stations = zip(longitudes, confidences).enumerated().map { offset, pair in
            station(index: offset, longitude: pair.0, power: powers[offset], confidence: pair.1)
        }
        return Fixture(route: route, stations: stations, constraint: PlannerConstraint(reserve: .init(percentage: 10)), startSoC: .init(percentage: startSoC))
    }

    private func station(index: Int, longitude: Double, power: Double, confidence: DataConfidence) -> ChargingStation {
        let source = ChargingDataObservation.SourceID(raw: "fixture")
        return ChargingStation(
            id: ChargingSiteID(),
            coordinate: Coordinate(latitude: 0, longitude: longitude),
            operatorIdentity: OrganizationIdentity(id: "operator-\(index)", displayName: "Station \(index)", role: .chargePointOperator),
            connectors: [ConnectorCapability(connectorType: .ccs, maxPower: .kilowatts(power))],
            observations: [ChargingDataObservation(source: source, upstreamStationID: "station-\(index)", fetchedAt: Date(timeIntervalSince1970: 0), freshness: .fresh, detailURL: nil)],
            identity: ChargingSiteIdentity(confidence: confidence, mergedFrom: [source])
        )
    }
}
