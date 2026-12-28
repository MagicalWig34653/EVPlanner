import EVCore

/// Reconciles station observations for planning-pipeline stage 6
/// (`docs/architecture/05-PLANNING-PIPELINE.md`). Ambiguous proximate records
/// remain separate but become `.uncertain`: this is the data-classification
/// half of phantom-charger protection. A later slice's `StopOptimizer` enforces
/// selection refusal; this resolver performs no selection.
public enum ChargingSiteIdentityResolver {
    public static func resolve(_ stations: [ChargingStation]) -> [ChargingStation] {
        let exactCollapsed = collapseSharedUpstreamIDs(stations)
        let groups = proximityGroups(exactCollapsed)
        return groups.flatMap { indices -> [ChargingStation] in
            let members = indices.map { exactCollapsed[$0] }
            guard members.count > 1 else { return members }

            if membersAgree(members) {
                return [merge(members)]
            }
            return members.map { station in
                replacingIdentity(
                    of: station,
                    with: ChargingSiteIdentity(
                        confidence: .uncertain,
                        mergedFrom: station.identity.mergedFrom
                    )
                )
            }
        }
    }

    private static func collapseSharedUpstreamIDs(_ stations: [ChargingStation]) -> [ChargingStation] {
        var unionFind = UnionFind(count: stations.count)
        var firstIndexByKey: [ObservationKey: Int] = [:]
        for (index, station) in stations.enumerated() {
            for observation in station.observations {
                let key = ObservationKey(
                    source: observation.source,
                    upstreamStationID: observation.upstreamStationID
                )
                if let firstIndex = firstIndexByKey[key] {
                    unionFind.union(index, firstIndex)
                } else {
                    firstIndexByKey[key] = index
                }
            }
        }

        return orderedGroups(count: stations.count, unionFind: &unionFind).map { indices in
            let first = stations[indices[0]]
            guard indices.count > 1 else { return first }
            var seen = Set<ChargingDataObservation>()
            let observations = indices.flatMap { stations[$0].observations }.filter { seen.insert($0).inserted }
            // A collapsed record's incoming `identity.confidence` may have
            // already been `.verified` (e.g. it arrived pre-merged from an
            // earlier resolution pass), but this step only ever proves
            // same-source duplication, never independent multi-source
            // agreement — capping here prevents that stale `.verified` from
            // surviving a collapse whose merged observations turn out to be
            // single-source after all (Codex review, Slice 7).
            return replacingObservations(
                of: first,
                with: observations,
                confidence: cappedConfidence(first.identity.confidence, observations: observations)
            )
        }
    }

    /// Never claims `.verified` on evidence that turns out to be
    /// single-source once the actual merged observation set is known; never
    /// upgrades a lower confidence on its own (that's `merge`'s job, not
    /// this capping helper's).
    private static func cappedConfidence(
        _ confidence: DataConfidence,
        observations: [ChargingDataObservation]
    ) -> DataConfidence {
        guard confidence == .verified else { return confidence }
        return Set(observations.map(\.source)).count > 1 ? .verified : .singleSource
    }

    private static func proximityGroups(_ stations: [ChargingStation]) -> [[Int]] {
        var unionFind = UnionFind(count: stations.count)
        guard stations.count > 1 else {
            return stations.isEmpty ? [] : [[0]]
        }
        for left in 0..<(stations.count - 1) {
            for right in (left + 1)..<stations.count
            where stations[left].coordinate.greatCircleDistance(to: stations[right].coordinate).meters <= 50 {
                unionFind.union(left, right)
            }
        }
        return orderedGroups(count: stations.count, unionFind: &unionFind)
    }

    /// Agreement must hold for the group as a whole, not for some pair
    /// within it (Codex review, Slice 7): checking only "some pair agrees"
    /// let a genuinely conflicting third member ride along into a merge
    /// decided by two other members' agreement (A-B agree, C disagrees, but
    /// all three merged anyway). Agreement holds only if every member
    /// shares the same operator, OR every member's `connectors` set has at
    /// least one connector type in common across the *entire* group (not
    /// just some pair) — computed as a running intersection.
    private static func membersAgree(_ members: [ChargingStation]) -> Bool {
        let firstOperatorID = members[0].operatorIdentity.id
        if members.allSatisfy({ $0.operatorIdentity.id == firstOperatorID }) {
            return true
        }

        var commonConnectorTypes = Set(members[0].connectors.map(\.connectorType))
        for member in members.dropFirst() {
            commonConnectorTypes.formIntersection(member.connectors.map(\.connectorType))
            if commonConnectorTypes.isEmpty { return false }
        }
        return !commonConnectorTypes.isEmpty
    }

    /// First-member coordinate, operator, access, and hours win intentionally;
    /// reconciling conflicting values is a known stage-6 simplification.
    private static func merge(_ members: [ChargingStation]) -> ChargingStation {
        let first = members[0]
        let observations = members.flatMap(\.observations)

        var connectorOrder: [ConnectorType] = []
        var connectorByType: [ConnectorType: ConnectorCapability] = [:]
        for connector in members.flatMap(\.connectors) {
            if connectorByType[connector.connectorType] == nil {
                connectorOrder.append(connector.connectorType)
            }
            if connector.maxPower > connectorByType[connector.connectorType]?.maxPower ?? .zero {
                connectorByType[connector.connectorType] = connector
            }
        }

        var seenProviderIDs = Set<String>()
        let providers = members.flatMap(\.mobilityProviders).filter {
            seenProviderIDs.insert($0.id).inserted
        }
        var seenSources = Set<ChargingDataObservation.SourceID>()
        let mergedFrom = members.flatMap { $0.identity.mergedFrom }.filter {
            seenSources.insert($0).inserted
        }
        let observationSources = Set(observations.map(\.source))

        return ChargingStation(
            id: first.id,
            coordinate: first.coordinate,
            operatorIdentity: first.operatorIdentity,
            mobilityProviders: providers,
            connectors: connectorOrder.compactMap { connectorByType[$0] },
            accessRestriction: first.accessRestriction,
            openingHours: first.openingHours,
            observations: observations,
            identity: ChargingSiteIdentity(
                confidence: observationSources.count > 1 ? .verified : .singleSource,
                mergedFrom: mergedFrom
            ),
            country: members.lazy.compactMap(\.country).first
        )
    }

    private static func replacingObservations(
        of station: ChargingStation,
        with observations: [ChargingDataObservation],
        confidence: DataConfidence
    ) -> ChargingStation {
        ChargingStation(
            id: station.id,
            coordinate: station.coordinate,
            operatorIdentity: station.operatorIdentity,
            mobilityProviders: station.mobilityProviders,
            connectors: station.connectors,
            accessRestriction: station.accessRestriction,
            openingHours: station.openingHours,
            observations: observations,
            identity: ChargingSiteIdentity(confidence: confidence, mergedFrom: station.identity.mergedFrom),
            country: station.country
        )
    }

    private static func replacingIdentity(
        of station: ChargingStation,
        with identity: ChargingSiteIdentity
    ) -> ChargingStation {
        ChargingStation(
            id: station.id,
            coordinate: station.coordinate,
            operatorIdentity: station.operatorIdentity,
            mobilityProviders: station.mobilityProviders,
            connectors: station.connectors,
            accessRestriction: station.accessRestriction,
            openingHours: station.openingHours,
            observations: station.observations,
            identity: identity,
            country: station.country
        )
    }

    private static func orderedGroups(count: Int, unionFind: inout UnionFind) -> [[Int]] {
        var order: [Int] = []
        var groups: [Int: [Int]] = [:]
        for index in 0..<count {
            let root = unionFind.find(index)
            if groups[root] == nil { order.append(root) }
            groups[root, default: []].append(index)
        }
        return order.compactMap { groups[$0] }
    }
}

private struct ObservationKey: Hashable {
    let source: ChargingDataObservation.SourceID
    let upstreamStationID: String
}

private struct UnionFind {
    private var parents: [Int]

    init(count: Int) {
        parents = Array(0..<count)
    }

    mutating func find(_ index: Int) -> Int {
        if parents[index] != index {
            parents[index] = find(parents[index])
        }
        return parents[index]
    }

    mutating func union(_ first: Int, _ second: Int) {
        let firstRoot = find(first)
        let secondRoot = find(second)
        if firstRoot != secondRoot {
            parents[secondRoot] = firstRoot
        }
    }
}
