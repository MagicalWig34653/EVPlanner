import EVCore
import Foundation

public enum ConstraintFilter {
    /// Applies charging feasibility constraints before later duration, price,
    /// and ranking work (`docs/architecture/05-PLANNING-PIPELINE.md`, stage 7).
    /// Global exclusions apply to every station. `.country`-scoped entries in
    /// `exclusions` (`PlannerConstraint.exclusions`, Slice 7) are matched
    /// against each station's real resolved country in `countries` — inert
    /// until a caller supplies that map (Codex review, Slice 9: this path
    /// was previously still dead even after `CountryPolicyResolver` shipped,
    /// because only the separate `countryPolicy`-owned exclusion list was
    /// activated, not this pre-existing constraint-level one). Exclusions
    /// from a resolved country policy apply to that station regardless of
    /// their own stored scope, because selecting the policy has already
    /// established country context.
    /// Weekly hours use the process's current time zone because the domain
    /// station does not yet carry its own local time zone.
    public static func filter(
        _ stations: [ChargingStation],
        connectors: [ConnectorType],
        minimumPower: Power?,
        exclusions: [ExclusionRule],
        countries: [ChargingSiteID: ISOCountryCode] = [:],
        countryPolicy: [ChargingSiteID: CountryChargingPolicy] = [:],
        asOf arrivalTime: Date
    ) -> [ChargingStation] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let weekday = calendar.component(.weekday, from: arrivalTime)
        let minute = calendar.component(.hour, from: arrivalTime) * 60
            + calendar.component(.minute, from: arrivalTime)

        let globallyExcludedIDs = Set(exclusions.compactMap { rule -> String? in
            guard rule.scope == .global else { return nil }
            return rule.organization.id
        })
        let countryScopedConstraintExclusions: [(country: ISOCountryCode, organizationID: String)] = exclusions.compactMap { rule in
            guard case let .country(code) = rule.scope else { return nil }
            return (code, rule.organization.id)
        }

        return stations.filter { station in
            // Connector compatibility and minimum power must both hold on
            // the SAME connector, not independently (Codex review, Slice
            // 7): a station with a compatible-but-underpowered connector
            // and an incompatible-but-powerful one must not pass just
            // because each check individually finds a satisfying connector.
            let usableConnectorExists = station.connectors.contains { connector in
                let typeOK = connectors.isEmpty || connectors.contains(connector.connectorType)
                let powerOK = minimumPower.map { connector.maxPower >= $0 } ?? true
                return typeOK && powerOK
            }
            guard usableConnectorExists else { return false }

            switch station.accessRestriction {
            case .customersOnly, .restricted:
                return false
            case .publicAccess, .unknown, nil:
                break
            }

            if case let .weekly(intervals)? = station.openingHours?.availability {
                guard intervals.contains(where: { matches($0, weekday: weekday, minute: minute) })
                else { return false }
            }

            let policyExcludedIDs = Set(
                countryPolicy[station.id]?.excluded.map(\.organization.id) ?? []
            )
            var excludedIDs = globallyExcludedIDs.union(policyExcludedIDs)
            if let country = countries[station.id] {
                for entry in countryScopedConstraintExclusions where entry.country == country {
                    excludedIDs.insert(entry.organizationID)
                }
            }
            guard !excludedIDs.contains(station.operatorIdentity.id) else { return false }
            guard !station.mobilityProviders.contains(where: {
                excludedIDs.contains($0.id)
            }) else { return false }
            return true
        }
    }

    /// `DayInterval` has no explicit "does this wrap past midnight" flag;
    /// `closesAtMinute < opensAtMinute` is the signal (e.g. 22:00-06:00
    /// represented as opens=1320, closes=360). A same-day interval matches
    /// only on its own weekday; an overnight interval matches from
    /// `opensAtMinute` through end-of-day on its own weekday, and from
    /// start-of-day through `closesAtMinute` on the FOLLOWING weekday
    /// (Codex review, Slice 7 — the previous version could never match an
    /// overnight interval at all).
    private static func matches(_ interval: OpeningHours.DayInterval, weekday: Int, minute: Int) -> Bool {
        if interval.closesAtMinute >= interval.opensAtMinute {
            return interval.weekday == weekday
                && minute >= interval.opensAtMinute
                && minute <= interval.closesAtMinute
        }
        let followingWeekday = interval.weekday == 7 ? 1 : interval.weekday + 1
        return (interval.weekday == weekday && minute >= interval.opensAtMinute)
            || (followingWeekday == weekday && minute <= interval.closesAtMinute)
    }
}
