import EVCore
import EVDomain
import Foundation

/// Orchestrates the implemented planning-pipeline stages: fetches the routes
/// once, energizes every alternative and compares the four shipped
/// optimization profiles on the selected one. Switching to another alternative
/// reuses the fetched routes.
public struct PlanTripUseCase: Sendable {
    private let directions: DirectionsPort
    private let vehicleProfiles: VehicleProfileRepository
    private let corridorCandidates: FindChargingStopCandidatesInCorridorUseCase
    private let personalTariffs: PersonalTariffRepository
    private let countryChargingPolicies: CountryChargingPolicyRepository

    public init(
        directions: DirectionsPort,
        vehicleProfiles: VehicleProfileRepository,
        corridorCandidates: FindChargingStopCandidatesInCorridorUseCase,
        personalTariffs: PersonalTariffRepository,
        countryChargingPolicies: CountryChargingPolicyRepository
    ) {
        self.directions = directions
        self.vehicleProfiles = vehicleProfiles
        self.corridorCandidates = corridorCandidates
        self.personalTariffs = personalTariffs
        self.countryChargingPolicies = countryChargingPolicies
    }

    public struct ProfileResult: Sendable, Equatable {
        public let profile: OptimizationProfile
        public let route: RouteCandidate
        public let optimizerResult: StopOptimizer.Result
        public let explanation: PlanExplanation
        public let tripCost: TripCostCalculator.TripCost

        public init(profile: OptimizationProfile, route: RouteCandidate, optimizerResult: StopOptimizer.Result, explanation: PlanExplanation, tripCost: TripCostCalculator.TripCost) {
            self.profile = profile
            self.route = route
            self.optimizerResult = optimizerResult
            self.explanation = explanation
            self.tripCost = tripCost
        }
    }

    /// One fetched route with its energy filled in and how far the vehicle
    /// gets on it.
    public struct RouteOption: Sendable, Equatable {
        public let candidate: RouteCandidate
        public let envelope: ReachabilityEnvelope

        public init(candidate: RouteCandidate, envelope: ReachabilityEnvelope) {
            self.candidate = candidate
            self.envelope = envelope
        }
    }

    /// What one planning run yields: the lines and the result computed for one
    /// of them, so they cannot describe different trips.
    public struct Outcome: Sendable, Equatable {
        public let routes: [RouteOption]
        public let selectedRouteID: RouteCandidateID
        public let results: [ProfileResult]

        public init(routes: [RouteOption], selectedRouteID: RouteCandidateID, results: [ProfileResult]) {
            self.routes = routes
            self.selectedRouteID = selectedRouteID
            self.results = results
        }
    }

    public enum PlanTripError: Error, Sendable, Equatable {
        case vehicleProfileNotFound
        case noRouteFound
    }

    public func plan(
        request: RouteRequest,
        startSoC: StateOfCharge,
        constraint: PlannerConstraint
    ) async throws -> Outcome {
        let vehicle = try await vehicle(for: request)
        let routes = try await directions.route(for: request).map { candidate in
            option(for: candidate, vehicle: vehicle, startSoC: startSoC, reserve: constraint.reserve)
        }
        guard let first = routes.first else {
            throw PlanTripError.noRouteFound
        }
        let results = try await profileResults(
            for: first.candidate, vehicle: vehicle, request: request, startSoC: startSoC, constraint: constraint
        )
        return Outcome(routes: routes, selectedRouteID: first.candidate.id, results: results)
    }

    /// Plans another of the already fetched routes, without asking the
    /// directions provider again.
    public func plan(
        routeID: RouteCandidateID,
        of outcome: Outcome,
        request: RouteRequest,
        startSoC: StateOfCharge,
        constraint: PlannerConstraint
    ) async throws -> Outcome {
        let vehicle = try await vehicle(for: request)
        guard let route = outcome.routes.first(where: { $0.candidate.id == routeID }) else {
            throw PlanTripError.noRouteFound
        }
        let results = try await profileResults(
            for: route.candidate, vehicle: vehicle, request: request, startSoC: startSoC, constraint: constraint
        )
        return Outcome(routes: outcome.routes, selectedRouteID: routeID, results: results)
    }

    private func vehicle(for request: RouteRequest) async throws -> VehicleProfile {
        guard let vehicle = try await vehicleProfiles.fetch(id: request.vehicleProfileID) else {
            throw PlanTripError.vehicleProfileNotFound
        }
        return vehicle
    }

    private func option(
        for candidate: RouteCandidate,
        vehicle: VehicleProfile,
        startSoC: StateOfCharge,
        reserve: StateOfCharge
    ) -> RouteOption {
        let segments = candidate.segments.map { segment in
            RouteSegment(
                polyline: segment.polyline,
                distance: segment.distance,
                expectedSpeed: segment.expectedSpeed,
                elevationDelta: segment.elevationDelta,
                ambientTemperature: segment.ambientTemperature,
                energyEstimate: SegmentEnergyEstimator.estimate(segment.drivingSegment(), vehicle: vehicle)
            )
        }
        let energized = RouteCandidate(
            id: candidate.id,
            polyline: candidate.polyline,
            segments: segments,
            expectedTravelTime: candidate.expectedTravelTime,
            trafficAware: candidate.trafficAware
        )
        let envelope = ReachabilityEnvelopeCalculator.envelope(
            for: segments.map { $0.drivingSegment() },
            vehicle: vehicle,
            startSoC: startSoC,
            reserve: reserve
        )
        return RouteOption(candidate: energized, envelope: envelope)
    }

    private func profileResults(
        for route: RouteCandidate,
        vehicle: VehicleProfile,
        request: RouteRequest,
        startSoC: StateOfCharge,
        constraint: PlannerConstraint
    ) async throws -> [ProfileResult] {
        // Reasonable first-cut composition defaults, intentionally named here
        // so later provider/coverage tuning does not masquerade as user input.
        let corridorHalfWidth = Distance.kilometers(5)
        let maximumTileSpan = Distance.kilometers(50)
        let corridor = CorridorTiler.tiles(
            along: route.polyline,
            corridorHalfWidth: corridorHalfWidth,
            maxTileSpan: maximumTileSpan
        )

        // Departure time is currently the opening-hours stand-in for every
        // candidate. Per-station ETA calculation is not available yet, so this
        // deliberately does not claim to model actual station arrival times.
        let configuredPolicies = try await countryChargingPolicies.fetchAll()
        let corridorResult = try await corridorCandidates.stations(
            inCorridor: corridor,
            connectors: vehicle.connectors.map(\.connectorType),
            minimumPower: constraint.minimumStationPower,
            exclusions: constraint.exclusions,
            countryPolicies: configuredPolicies,
            globalDefaultPolicy: .globalDefault,
            asOf: request.departureDate
        )

        // GoingElectric supplies no live price field (06-API-CONTRACT.md), so
        // `observations` is always empty in practice today — real per-station
        // provider pricing is a future provider-integration slice.
        // `EffectivePriceResolver` still resolves a real, non-fabricated
        // `EffectivePrice` from whatever `PersonalTariff`s the user has
        // configured, per ADR-0012.
        let tariffs = try await personalTariffs.fetchAll()
        var effectivePrices: [ChargingSiteID: EffectivePrice] = [:]
        for station in corridorResult.stations {
            effectivePrices[station.id] = EffectivePriceResolver.resolve(
                candidateCountry: corridorResult.countries[station.id],
                candidateOrganizations: [station.operatorIdentity] + station.mobilityProviders,
                observations: [],
                tariffs: tariffs,
                asOf: request.departureDate
            )
        }

        let profiles: [OptimizationProfile] = [.fastest, .cheapest, .balanced, .fewestStops]
        return profiles.map { profile in
            let optimizerResult = StopOptimizer.optimize(
                route: route,
                candidateStations: corridorResult.stations,
                vehicle: vehicle,
                constraint: constraint,
                startSoC: startSoC,
                profile: profile,
                effectivePrices: effectivePrices,
                countryPolicies: corridorResult.countryPolicies
            )
            let tripCost = TripCostCalculator.total(for: optimizerResult.plan)
            // Every stage's facts are already typed data (05-PLANNING-PIPELINE.md
            // stage 12) — the explanation is aggregation, not new computation.
            // Country-policy facts are attached only for stations that were
            // actually selected, matching the optimizer's own per-selected-
            // stop fact granularity rather than reporting every candidate.
            let countryFacts = optimizerResult.plan.compactMap { corridorResult.countryPolicyFacts[$0.station.id] }
            let priceFacts = optimizerResult.plan.map(\.effectivePrice.explanation)
            let explanation = PlanExplanationBuilder.build(
                from: optimizerResult.facts + countryFacts + priceFacts + tripCost.facts
            )
            return ProfileResult(
                profile: profile,
                route: route,
                optimizerResult: optimizerResult,
                explanation: explanation,
                tripCost: tripCost
            )
        }
    }
}
