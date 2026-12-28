import EVCore

/// Stage 11 of `docs/Architecture/05-PLANNING-PIPELINE.md`: a forward-DAG
/// minimum-cost search using the versioned weighting profiles from ADR-0011.
public enum StopOptimizer {
    public struct Result: Sendable, Equatable, Codable, Hashable {
        public let plan: [ChargingStopPlan]
        public let infeasible: Bool
        public let facts: [PlanExplanation.Fact]

        public init(plan: [ChargingStopPlan], infeasible: Bool, facts: [PlanExplanation.Fact]) {
            self.plan = plan
            self.infeasible = infeasible
            self.facts = facts
        }
    }

    private struct RankedCandidate {
        let candidate: ChargingStopCandidate
        let distanceAlongRoute: Distance
        let confidence: DataConfidence
        /// Net energy used from the trip start to this point, projected once
        /// because the search asks for it on every transition.
        let energyAlongRoute: Energy
        /// Best power this car can draw here; `nil` if no plug fits.
        let chargePower: Power?
    }

    private struct SearchNode {
        let candidateIndex: Int
        let arrivalSoC: StateOfCharge
        let departureSoC: StateOfCharge
        let duration: Duration
        let cost: Double
        let predecessor: Int?
    }

    private struct SearchResult {
        let nodes: [SearchNode]
        let destinationPredecessor: Int?
        let cost: Double
    }

    private static let socBucketStep = 0.05
    private static let thinningSegmentMeters = 10_000.0
    /// Charge to this target unless already above it — a deliberate,
    /// documented simplification (Codex review, Slice 8, confirmed this is
    /// an accepted scope decision, not a hidden bug): the search does not
    /// explore *how much* to charge at a stop, only *which* stops to visit.
    /// A route whose only feasible completion needs a departure SoC above
    /// this fixed target is reported infeasible even though a real charger
    /// could in principle charge further — dynamically choosing a
    /// per-stop target (e.g. "charge just enough to reach the next
    /// candidate/destination") is real future work, not this slice's job,
    /// exactly like Slice 1's elevation-data gap and Slice 4's route-average
    /// speed. Flagged explicitly in `PROGRESS.md`'s Slice 8 section as a
    /// remaining risk, not silently accepted.
    private static let targetDepartureSoC = StateOfCharge(percentage: 80)

    public static func optimize(route: RouteCandidate, candidateStations: [ChargingStation], vehicle: VehicleProfile, constraint: PlannerConstraint, startSoC: StateOfCharge, profile: OptimizationProfile, effectivePrices: [ChargingSiteID: EffectivePrice] = [:], countryPolicies: [ChargingSiteID: CountryChargingPolicy] = [:]) -> Result {
        let candidates = buildCandidates(route: route, stations: candidateStations, vehicle: vehicle, constraint: constraint, startSoC: startSoC)
        let profileFact = PlanExplanation.Fact(
            stage: .stopOptimization,
            statement: "Optimization profile '\(profile.id)' v\(profile.version) used",
            appliedRule: "OptimizationProfile(\(profile.id), v\(profile.version))"
        )
        // The first along-route candidate with a resolved price anchors
        // every monetary comparison this search makes — derived from
        // `candidates` (already sorted by `distanceAlongRoute`), never from
        // `effectivePrices.values` directly, since `Dictionary` iteration
        // order is not guaranteed and would make the reference (and
        // therefore which candidates compare as "neutral") nondeterministic
        // between runs of the identical input. A candidate whose resolved
        // price is in a different currency is never compared numerically
        // against this reference (Codex review, Slice 9 — raw minor-unit
        // numbers were previously compared across candidates regardless of
        // currency, e.g. treating CHF 10 and EUR 9 as directly comparable
        // costs on a border-crossing route); see `monetaryCostTerm` below.
        let referenceCurrency = candidates.lazy.compactMap {
            effectivePrices[$0.candidate.station.id]?.amount?.currency ?? effectivePrices[$0.candidate.station.id]?.range?.lowerBound.currency
        }.first

        // Every candidate is offered to the search regardless of its own
        // origin-only `feasible` flag: a station only reachable after an
        // earlier charging stop is a completely normal, expected part of a
        // multi-stop plan, not something to exclude up front (Codex review,
        // Slice 8 — filtering by origin-only feasibility here silently
        // removed every station a real multi-stop route would actually
        // need). Real reachability is (re)checked per transition in
        // `considerTransition`, from wherever the search currently is, not
        // from the trip's absolute start.
        let searchable = thinned(candidates, effectivePrices: effectivePrices, countryPolicies: countryPolicies, referenceCurrency: referenceCurrency)
        let trusted = searchable.filter { $0.confidence != .uncertain }
        if let search = search(route: route, candidates: trusted, vehicle: vehicle, constraint: constraint, startSoC: startSoC, profile: profile, effectivePrices: effectivePrices, countryPolicies: countryPolicies, referenceCurrency: referenceCurrency) {
            return successfulResult(search: search, searchedCandidates: trusted, allCandidates: candidates, profile: profile, effectivePrices: effectivePrices, profileFact: profileFact)
        }

        if search(route: route, candidates: searchable, vehicle: vehicle, constraint: constraint, startSoC: startSoC, profile: profile, effectivePrices: effectivePrices, countryPolicies: countryPolicies, referenceCurrency: referenceCurrency) != nil {
            let fact = PlanExplanation.Fact(
                stage: .stopOptimization,
                statement: "A leg required an uncertain-confidence charging candidate; none was selected as a workaround",
                appliedRule: "phantom-charger-protection"
            )
            return Result(plan: [], infeasible: true, facts: [profileFact, fact])
        }

        let fact = PlanExplanation.Fact(
            stage: .stopOptimization,
            statement: "No feasible charging sequence exists at all",
            appliedRule: "reachability-reserve"
        )
        return Result(plan: [], infeasible: true, facts: [profileFact, fact])
    }

    private static func buildCandidates(route: RouteCandidate, stations: [ChargingStation], vehicle: VehicleProfile, constraint: PlannerConstraint, startSoC: StateOfCharge) -> [RankedCandidate] {
        stations.compactMap { station in
            guard let nearest = route.polyline.nearestPoint(to: station.coordinate),
                  let arrival = RouteEnergyProjector.stateOfCharge(atDistance: nearest.distanceAlongRoute, along: route.segments, startSoC: startSoC, batteryCapacity: vehicle.usableBatteryCapacity),
                  let energy = RouteEnergyProjector.netEnergyConsumed(upTo: nearest.distanceAlongRoute, along: route.segments)
            else { return nil }
            // Only plugs the car has count, each capped by the car's own limit for it.
            let chargePower = station.connectors.compactMap { offered in
                vehicle.connectors.first { $0.connectorType == offered.connectorType }.map { min($0.maxPower, offered.maxPower) }
            }.max()
            // `feasible` here means "reachable directly from the trip's
            // absolute start" - informational on the public
            // `ChargingStopCandidate` (e.g. for a UI badge), never used to
            // decide which candidates the search below is allowed to
            // consider (see the comment in `optimize` above).
            return RankedCandidate(
                candidate: ChargingStopCandidate(station: station, arrivalSoC: arrival, feasible: arrival >= constraint.reserve, detour: nearest.distanceFromRoute),
                distanceAlongRoute: nearest.distanceAlongRoute,
                confidence: station.identity.confidence,
                energyAlongRoute: energy,
                chargePower: chargePower
            )
        }.sorted { $0.distanceAlongRoute < $1.distanceAlongRoute }
    }

    /// A long corridor holds thousands of stations, far too many to search
    /// pairwise. Per 10 km only those survive that can win: the first and
    /// last (reachability), the fastest, the nearest to the route, the
    /// cheapest and a preferred provider. Uncertain stations are thinned
    /// separately so they never displace a trusted one.
    private static func thinned(_ candidates: [RankedCandidate], effectivePrices: [ChargingSiteID: EffectivePrice], countryPolicies: [ChargingSiteID: CountryChargingPolicy], referenceCurrency: CurrencyCode?) -> [RankedCandidate] {
        struct Key: Hashable {
            let segment: Int
            let uncertain: Bool
        }
        // Ranked with the search's own terms, so that thinning never removes
        // what the search would have preferred. Only the order matters here,
        // hence no bound.
        func cost(_ index: Int) -> Double {
            monetaryCostTerm(effectivePrices[candidates[index].candidate.station.id], referenceCurrency: referenceCurrency, bound: .greatestFiniteMagnitude)
        }
        func isPriced(_ index: Int) -> Bool {
            let resolved = effectivePrices[candidates[index].candidate.station.id]
            return resolved?.amount != nil || resolved?.range != nil
        }
        func weight(_ index: Int) -> Double? {
            preferenceWeight(of: candidates[index].candidate.station, countryPolicies: countryPolicies)
        }
        let usable = candidates.indices.filter { (candidates[$0].chargePower ?? .zero) > .zero }
        let groups = Dictionary(grouping: usable) {
            Key(segment: Int(candidates[$0].distanceAlongRoute.meters / thinningSegmentMeters), uncertain: candidates[$0].confidence == .uncertain)
        }
        var kept = Set<Int>()
        for members in groups.values {
            let fastest = members.max {
                (candidates[$0].chargePower ?? .zero, candidates[$1].candidate.detour) < (candidates[$1].chargePower ?? .zero, candidates[$0].candidate.detour)
            }
            let nearest = members.min { candidates[$0].candidate.detour < candidates[$1].candidate.detour }
            // Both: the search scores an unpriced station as free, while a
            // cheap priced one can still win on the other terms.
            let free = members.first { !isPriced($0) }
            let cheapest = members.filter(isPriced).min { cost($0) < cost($1) }
            let preferred = members.filter { weight($0) != nil }.max { weight($0)! < weight($1)! }
            kept.formUnion([members.first, members.last, fastest, nearest, free, cheapest, preferred].compactMap { $0 })
        }
        return kept.sorted().map { candidates[$0] }
    }

    private static func search(route: RouteCandidate, candidates: [RankedCandidate], vehicle: VehicleProfile, constraint: PlannerConstraint, startSoC: StateOfCharge, profile: OptimizationProfile, effectivePrices: [ChargingSiteID: EffectivePrice], countryPolicies: [ChargingSiteID: CountryChargingPolicy], referenceCurrency: CurrencyCode?) -> SearchResult? {
        // The route's own segments are this function's ground truth for
        // "how far is the destination" - `route.polyline.geometricLength`
        // is a separate, independently-computed great-circle recomputation
        // that need not exactly equal the sum of adapter-reported segment
        // distances `RouteEnergyProjector` actually walks (Codex review,
        // Slice 8). Using the segments' own total keeps every distance
        // this function reasons about self-consistent.
        //
        // Residual, accepted risk (second Codex review pass, Slice 8): a
        // candidate's own `distanceAlongRoute` still comes from
        // `Polyline.nearestPoint`, which measures in `route.polyline`'s
        // great-circle geometry space, not this segment-distance space -
        // and `edgeCost`/`finalLegDrivingCost` below still prorate driving
        // time against `route.polyline.geometricLength` for the same
        // reason. For real MapKit-sourced routes these two distance
        // measures are typically close (both approximate the same
        // driven path), so this is not expected to change which stops get
        // selected in practice, but it is not proven equal, and a small
        // skew could in principle flip a reserve-boundary reachability
        // decision very close to the limit. Fully reconciling this would
        // mean reprojecting every candidate's distance into segment-sum
        // space (or vice versa) - real future work, not resolved here.
        let destination = route.segments.reduce(Distance.zero) { $0 + $1.distance }
        if let arrival = RouteEnergyProjector.stateOfCharge(atDistance: destination, along: route.segments, startSoC: startSoC, batteryCapacity: vehicle.usableBatteryCapacity), arrival >= constraint.reserve {
            return SearchResult(nodes: [], destinationPredecessor: nil, cost: 0)
        }

        let routeLength = route.polyline.geometricLength.meters
        var nodes: [SearchNode] = []
        var activeNodeIndices: [Int] = []

        for candidateIndex in candidates.indices {
            let candidate = candidates[candidateIndex]
            var bestByBucket: [Int: SearchNode] = [:]

            considerTransition(
                to: candidate,
                candidateIndex: candidateIndex,
                departureSoC: startSoC,
                previousDistance: .zero,
                previousEnergy: .zero,
                routeLength: routeLength,
                predecessorCost: 0,
                predecessor: nil,
                route: route,
                vehicle: vehicle,
                constraint: constraint,
                profile: profile,
                effectivePrices: effectivePrices,
                countryPolicies: countryPolicies,
                referenceCurrency: referenceCurrency,
                bestByBucket: &bestByBucket
            )

            for nodeIndex in activeNodeIndices {
                let node = nodes[nodeIndex]
                let previous = candidates[node.candidateIndex]
                guard previous.distanceAlongRoute < candidate.distanceAlongRoute else { continue }
                considerTransition(
                    to: candidate,
                    candidateIndex: candidateIndex,
                    departureSoC: node.departureSoC,
                    previousDistance: previous.distanceAlongRoute,
                    previousEnergy: previous.energyAlongRoute,
                    routeLength: routeLength,
                    predecessorCost: node.cost,
                    predecessor: nodeIndex,
                    route: route,
                    vehicle: vehicle,
                    constraint: constraint,
                    profile: profile,
                    effectivePrices: effectivePrices,
                    countryPolicies: countryPolicies,
                    referenceCurrency: referenceCurrency,
                    bestByBucket: &bestByBucket
                )
            }

            for node in bestByBucket.values {
                activeNodeIndices.append(nodes.count)
                nodes.append(node)
            }
        }

        var winningNode: Int?
        var winningCost = Double.infinity
        for nodeIndex in activeNodeIndices {
            let node = nodes[nodeIndex]
            let nodeDistance = candidates[node.candidateIndex].distanceAlongRoute
            guard let destinationSoC = RouteEnergyProjector.stateOfCharge(
                from: nodeDistance, to: destination, along: route.segments,
                startSoC: node.departureSoC, batteryCapacity: vehicle.usableBatteryCapacity
            ), destinationSoC >= constraint.reserve else { continue }

            // The final driving leg from this stop to the destination has
            // its own cost (driving time only - there is no further
            // charging, detour, or reliability decision once this is the
            // last stop) that must be added before comparing candidates;
            // omitting it silently biased every profile toward whichever
            // stop happened to be nearest the destination (Codex review,
            // Slice 8).
            let finalLegCost = finalLegDrivingCost(route: route, routeLength: routeLength, from: nodeDistance, to: destination, profile: profile)
            let totalCost = node.cost + finalLegCost
            if totalCost < winningCost {
                winningCost = totalCost
                winningNode = nodeIndex
            }
        }
        guard let winningNode else { return nil }
        return SearchResult(nodes: nodes, destinationPredecessor: winningNode, cost: winningCost)
    }

    private static func considerTransition(to ranked: RankedCandidate, candidateIndex: Int, departureSoC: StateOfCharge, previousDistance: Distance, previousEnergy: Energy, routeLength: Double, predecessorCost: Double, predecessor: Int?, route: RouteCandidate, vehicle: VehicleProfile, constraint: PlannerConstraint, profile: OptimizationProfile, effectivePrices: [ChargingSiteID: EffectivePrice], countryPolicies: [ChargingSiteID: CountryChargingPolicy], referenceCurrency: CurrencyCode?, bestByBucket: inout [Int: SearchNode]) {
        // Projected from `previousDistance` (the trip start, or wherever
        // the predecessor stop actually is), never from the route's
        // absolute start again - reusing the single-origin projection here
        // was the root cause of the Slice 8 multi-stop defect Codex review
        // found: it re-consumed energy for the whole 0→candidate span on
        // every transition, instead of only the span actually being driven.
        let arrival = departureSoC - .fraction(of: ranked.energyAlongRoute - previousEnergy, ofCapacity: vehicle.usableBatteryCapacity)
        guard arrival >= constraint.reserve, let chargePower = ranked.chargePower, chargePower > .zero else { return }

        let target = max(arrival, targetDepartureSoC)
        guard let duration = ChargingDurationEstimator.duration(from: arrival, to: target, batteryCapacity: vehicle.usableBatteryCapacity, curve: vehicle.chargingCurve, vehicleChargeLimit: chargePower, stationPowerLimit: chargePower) else { return }

        let transitionCost = edgeCost(
            route: route,
            routeLength: routeLength,
            from: previousDistance,
            candidate: ranked,
            chargingDuration: duration,
            profile: profile,
            effectivePrices: effectivePrices,
            countryPolicies: countryPolicies,
            referenceCurrency: referenceCurrency
        )
        let node = SearchNode(candidateIndex: candidateIndex, arrivalSoC: arrival, departureSoC: target, duration: duration, cost: predecessorCost + transitionCost, predecessor: predecessor)
        // Clamped so a boundary arrival of exactly 100% (or any
        // out-of-range value) never produces an extra bucket beyond the
        // 0...(1/socBucketStep - 1) range every other arrival falls into
        // (Codex review, Slice 8).
        let maxBucket = Int((1 / socBucketStep).rounded(.down)) - 1
        let bucket = min(max(Int((arrival.percentage / 100 / socBucketStep).rounded(.down)), 0), maxBucket)
        if bestByBucket[bucket] == nil || node.cost < bestByBucket[bucket]!.cost {
            bestByBucket[bucket] = node
        }
    }

    /// A resolved price is only ever compared numerically against other
    /// candidates when it shares `referenceCurrency` (Codex review, Slice
    /// 9): comparing raw minor-unit magnitudes across different
    /// currencies with no exchange-rate model — e.g. treating CHF 10 and
    /// EUR 9 as directly comparable — could select the wrong stop on a
    /// border-crossing route. A currency mismatch uses the neutral 0.5
    /// midpoint (the same constant the preference term already
    /// uses for "no data recorded") — NOT zero: zero would mean "this
    /// costs nothing," which is false and would perversely make crossing
    /// into a different currency the cheapest possible outcome, worse
    /// than the original comparison bug. Zero remains reserved for a
    /// candidate with genuinely no resolved price at all (no amount, no
    /// range) — a materially different, already-reviewed state where
    /// "no data" is honestly distinct from "real but incomparable data."
    private static func monetaryCostTerm(_ resolvedPrice: EffectivePrice?, referenceCurrency: CurrencyCode?, bound: Double) -> Double {
        let term: Double
        if let amount = resolvedPrice?.amount {
            term = amount.currency == referenceCurrency || referenceCurrency == nil
                ? normalized(Double(amount.minorUnits) / 100, bound: bound)
                : 0.5
        } else if let range = resolvedPrice?.range {
            term = range.lowerBound.currency == referenceCurrency || referenceCurrency == nil
                ? normalized((Double(range.lowerBound.minorUnits) + Double(range.upperBound.minorUnits)) / 200, bound: bound)
                : 0.5
        } else {
            term = normalized(0, bound: bound)
        }
        return term
    }

    /// Weight of the first matching preference of the station's country
    /// policy; `nil` if none matches.
    private static func preferenceWeight(of station: ChargingStation, countryPolicies: [ChargingSiteID: CountryChargingPolicy]) -> Double? {
        let organizations = Set([station.operatorIdentity.id] + station.mobilityProviders.map(\.id))
        return countryPolicies[station.id]?.preferred.first { organizations.contains($0.organization.id) }?.weight
    }

    /// Driving time is prorated using route-average speed. Resolved point
    /// prices (or range midpoints) and the station's resolved country-policy
    /// preference contribute candidate-specific signals. Amenity fit remains
    /// excluded until stage 10 supplies real ranked amenity data.
    private static func edgeCost(route: RouteCandidate, routeLength: Double, from previousDistance: Distance, candidate: RankedCandidate, chargingDuration: Duration, profile: OptimizationProfile, effectivePrices: [ChargingSiteID: EffectivePrice], countryPolicies: [ChargingSiteID: CountryChargingPolicy], referenceCurrency: CurrencyCode?) -> Double {
        let distanceBetween = max(candidate.distanceAlongRoute.meters - previousDistance.meters, 0)
        let drivingSeconds = routeLength > 0 ? route.expectedTravelTime.seconds * distanceBetween / routeLength : 0
        let bounds = profile.normalizationBounds
        let driving = normalized(drivingSeconds, bound: bounds.maxDrivingTimeSeconds)
        let charging = normalized(chargingDuration.seconds, bound: bounds.maxChargingTimeSeconds)
        let detour = normalized(candidate.candidate.detour.meters, bound: bounds.maxDetourMeters)
        let risk = 1 - confidenceScore(candidate.confidence)
        let station = candidate.candidate.station
        let monetaryCostTerm = monetaryCostTerm(effectivePrices[station.id], referenceCurrency: referenceCurrency, bound: bounds.maxMonetaryCost)
        // A neutral midpoint truthfully means no preference was recorded for
        // this specific station (neither preferred nor excluded). Unlike a
        // systemic placeholder, real matching preferences still differentiate
        // candidates through their own weights.
        let providerPreferenceTerm = preferenceWeight(of: station, countryPolicies: countryPolicies).map {
            1 - min(max($0, 0), 1)
        } ?? 0.5
        let weights = profile.weights
        return weights.drivingTime * driving
            + weights.chargingTime * charging
            + weights.monetaryCost * monetaryCostTerm
            + weights.detourDistance * detour
            + weights.reliabilityRisk * risk
            + weights.providerPreference * providerPreferenceTerm
    }

    /// The driving-only cost of the final leg from a chosen stop (or the
    /// trip start, for a zero-stop plan) to the destination - no charging,
    /// detour, or reliability term applies once nothing more is being
    /// selected.
    private static func finalLegDrivingCost(route: RouteCandidate, routeLength: Double, from: Distance, to: Distance, profile: OptimizationProfile) -> Double {
        let distanceBetween = max(to.meters - from.meters, 0)
        let drivingSeconds = routeLength > 0 ? route.expectedTravelTime.seconds * distanceBetween / routeLength : 0
        return profile.weights.drivingTime * normalized(drivingSeconds, bound: profile.normalizationBounds.maxDrivingTimeSeconds)
    }

    private static func normalized(_ value: Double, bound: Double) -> Double {
        guard value.isFinite, bound.isFinite, bound > 0 else { return value <= 0 ? 0 : 1 }
        return min(max(value / bound, 0), 1)
    }

    private static func confidenceScore(_ confidence: DataConfidence) -> Double {
        switch confidence {
        case .verified: 1
        case .singleSource: 0.6
        case .uncertain: 0.2
        }
    }

    private static func successfulResult(search: SearchResult, searchedCandidates: [RankedCandidate], allCandidates: [RankedCandidate], profile: OptimizationProfile, effectivePrices: [ChargingSiteID: EffectivePrice], profileFact: PlanExplanation.Fact) -> Result {
        var pathNodeIndices: [Int] = []
        var cursor = search.destinationPredecessor
        while let index = cursor {
            pathNodeIndices.append(index)
            cursor = search.nodes[index].predecessor
        }
        pathNodeIndices.reverse()
        let selectedStationIDs = Set(pathNodeIndices.map { searchedCandidates[search.nodes[$0].candidateIndex].candidate.station.id })
        let alternatives = allCandidates.filter { !selectedStationIDs.contains($0.candidate.station.id) }

        var facts = [profileFact]
        let plans = pathNodeIndices.map { nodeIndex -> ChargingStopPlan in
            let node = search.nodes[nodeIndex]
            let ranked = searchedCandidates[node.candidateIndex]
            let fact = PlanExplanation.Fact(
                stage: .stopOptimization,
                statement: "Selected under profile '\(profile.id)' v\(profile.version) (minimum-cost path; winning cost \(search.cost))",
                appliedRule: "OptimizationProfile(\(profile.id), v\(profile.version))"
            )
            facts.append(fact)
            // Non-selected candidates, including infeasible and uncertain ones,
            // attach to the closest selected stop by along-route distance. This
            // is a transparent proximity heuristic, not a ranking claim.
            let attached = alternatives.filter { alternative in
                pathNodeIndices.min(by: {
                    abs(searchedCandidates[search.nodes[$0].candidateIndex].distanceAlongRoute.meters - alternative.distanceAlongRoute.meters)
                        < abs(searchedCandidates[search.nodes[$1].candidateIndex].distanceAlongRoute.meters - alternative.distanceAlongRoute.meters)
                }) == nodeIndex
            }.map(\.candidate)
            let effectivePrice = effectivePrices[ranked.candidate.station.id] ?? EffectivePrice(
                amount: nil,
                range: nil,
                source: .providerObservation,
                confidence: .uncertain,
                explanation: PlanExplanation.Fact(
                    stage: .priceResolution,
                    statement: "No price was resolved for station \(ranked.candidate.station.id)",
                    appliedRule: "price-unavailable"
                )
            )
            return ChargingStopPlan(id: ChargingStopID(), station: ranked.candidate.station, arrivalSoC: node.arrivalSoC, departureSoC: node.departureSoC, estimatedDuration: node.duration, effectivePrice: effectivePrice, reasonSelected: fact, alternatives: attached)
        }
        return Result(plan: plans, infeasible: false, facts: facts)
    }
}
