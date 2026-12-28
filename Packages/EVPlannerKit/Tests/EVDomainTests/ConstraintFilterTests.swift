import EVCore
import Foundation
import Testing
@testable import EVDomain

@Suite("ConstraintFilter")
struct ConstraintFilterTests {
    private let arrival = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func connectorCompatibilityPassesAndFailsWhileEmptyMeansUnfiltered() {
        let station = makeStation(connectors: [capability(.ccs, 150)])
        #expect(filter([station], connectors: [.ccs]) == [station])
        #expect(filter([station], connectors: [.chademo]).isEmpty)
        #expect(filter([station], connectors: []) == [station])
    }

    @Test func restrictedAccessFailsWhileUnknownAndMissingPass() {
        let restricted = makeStation(access: .restricted(note: "Fleet only"))
        let customersOnly = makeStation(access: .customersOnly(note: "Hotel guests"))
        let unknown = makeStation(access: .unknown)
        let missing = makeStation(access: nil)
        #expect(filter([restricted]).isEmpty)
        #expect(filter([customersOnly]).isEmpty)
        #expect(filter([unknown, missing]) == [unknown, missing])
    }

    @Test func weeklyHoursPassInsideIntervalAndFailOutsideIt() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let weekday = calendar.component(.weekday, from: arrival)
        let minute = calendar.component(.hour, from: arrival) * 60
            + calendar.component(.minute, from: arrival)
        let open = makeStation(hours: OpeningHours(availability: .weekly([
            .init(weekday: weekday, opensAtMinute: minute - 1, closesAtMinute: minute + 1),
        ])))
        let closed = makeStation(hours: OpeningHours(availability: .weekly([
            .init(weekday: weekday, opensAtMinute: minute + 10, closesAtMinute: minute + 20),
        ])))
        let unknown = makeStation(hours: OpeningHours(availability: .unknown))

        #expect(filter([open, closed, unknown]) == [open, unknown])
    }

    @Test func minimumPowerPassesAndFailsWhileNilMeansUnfiltered() {
        let station = makeStation(connectors: [capability(.ccs, 100)])
        #expect(filter([station], minimumPower: .kilowatts(100)) == [station])
        #expect(filter([station], minimumPower: .kilowatts(101)).isEmpty)
        #expect(filter([station], minimumPower: nil) == [station])
    }

    /// Codex review, Slice 7: connector compatibility and minimum power were
    /// previously checked independently, so a station whose only compatible
    /// connector is underpowered — and whose only high-power connector is
    /// incompatible — incorrectly passed. Both checks must hold on the same
    /// connector.
    @Test func connectorCompatibilityAndMinimumPowerMustHoldOnTheSameConnector() {
        let station = makeStation(connectors: [
            capability(.ccs, 50),
            capability(.chademo, 150),
        ])
        #expect(
            filter([station], connectors: [.ccs], minimumPower: .kilowatts(100)).isEmpty,
            "The compatible connector is underpowered and the powerful one is incompatible"
        )
        #expect(filter([station], connectors: [.ccs], minimumPower: .kilowatts(50)) == [station])
    }

    /// Codex review, Slice 7: an interval with `closesAtMinute < opensAtMinute`
    /// (e.g. 22:00-06:00) previously could never match at all, since the
    /// original check required `opens <= minute <= closes` on a single day.
    @Test func overnightWeeklyIntervalMatchesAcrossMidnight() {
        let weekday = calendar.component(.weekday, from: arrival)
        let followingWeekday = weekday == 7 ? 1 : weekday + 1

        // 22:00 on `weekday` through 06:00 on `followingWeekday`.
        let overnight = OpeningHours.DayInterval(weekday: weekday, opensAtMinute: 22 * 60, closesAtMinute: 6 * 60)
        let station = makeStation(hours: OpeningHours(availability: .weekly([overnight])))

        #expect(filter([station], asOf: dateAt(weekday: weekday, hour: 23, minute: 0)) == [station])
        #expect(filter([station], asOf: dateAt(weekday: followingWeekday, hour: 3, minute: 0)) == [station])
        #expect(filter([station], asOf: dateAt(weekday: weekday, hour: 12, minute: 0)).isEmpty)
    }

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar
    }

    /// Walks forward from `arrival` (at most a week) to the next instant on
    /// `weekday` at the given local hour/minute — used to exercise
    /// `ConstraintFilter`'s weekday/minute matching deterministically
    /// without hand-computing a raw `Date` offset.
    private func dateAt(weekday: Int, hour: Int, minute: Int) -> Date {
        var date = arrival
        let calendar = self.calendar
        while calendar.component(.weekday, from: date) != weekday {
            date = calendar.date(byAdding: .day, value: 1, to: date)!
        }
        return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: date)!
    }

    @Test func globalExclusionMatchesOperatorOrMobilityProvider() {
        let provider = organization("provider", role: .mobilityProvider)
        let station = makeStation(mobilityProviders: [provider])
        let operatorRule = ExclusionRule(
            organization: station.operatorIdentity,
            scope: .global,
            reason: "User excluded operator"
        )
        let providerRule = ExclusionRule(
            organization: provider,
            scope: .global,
            reason: "User excluded provider"
        )
        let unrelatedRule = ExclusionRule(
            organization: organization("other"),
            scope: .global,
            reason: "Unrelated"
        )

        #expect(filter([station], exclusions: [operatorRule]).isEmpty)
        #expect(filter([station], exclusions: [providerRule]).isEmpty)
        #expect(filter([station], exclusions: [unrelatedRule]) == [station])
    }

    @Test func countryScopedConstraintRuleStaysInertWithoutAResolvedCountry() {
        let station = makeStation()
        let rule = ExclusionRule(
            organization: station.operatorIdentity,
            scope: .country(ISOCountryCode(raw: "DE")),
            reason: "Exclude in Germany"
        )

        #expect(
            filter([station], exclusions: [rule]) == [station],
            "A country-scoped rule must not be evaluated when no resolved country is supplied for the station"
        )
    }

    /// The direct proof for the Codex-review-found gap: `PlannerConstraint`'s
    /// own `.country`-scoped exclusions (Slice 7) were still silently inert
    /// even after Slice 9 shipped `CountryPolicyResolver`, because only the
    /// separate `countryPolicy`-owned exclusion list was activated. This
    /// exercises the `exclusions` parameter's own country-scoped entry
    /// directly, with a real resolved country supplied via `countries`.
    @Test func countryScopedConstraintRuleExcludesOnceARealCountryIsResolved() {
        let excluded = makeStation()
        let elsewhere = makeStation()
        let rule = ExclusionRule(
            organization: excluded.operatorIdentity,
            scope: .country(ISOCountryCode(raw: "DE")),
            reason: "Exclude in Germany"
        )

        let result = filter(
            [excluded, elsewhere],
            exclusions: [rule],
            countries: [excluded.id: ISOCountryCode(raw: "DE"), elsewhere.id: ISOCountryCode(raw: "FR")]
        )

        #expect(!result.contains { $0.id == excluded.id })
        #expect(result.contains { $0.id == elsewhere.id })
    }

    @Test func resolvedCountryPolicyExcludesOnlyCoveredStation() {
        let covered = makeStation()
        let uncovered = makeStation()
        let rule = ExclusionRule(
            organization: covered.operatorIdentity,
            scope: .country(ISOCountryCode(raw: "DE")),
            reason: "Excluded by the resolved German policy"
        )
        let policy = CountryChargingPolicy(
            id: CountryChargingPolicyID(),
            country: ISOCountryCode(raw: "DE"),
            preferred: [],
            allowed: [],
            excluded: [rule],
            roamingConstraint: nil,
            rankingWeight: 1,
            fallbackBehavior: .permissive
        )

        #expect(
            filter([covered, uncovered], countryPolicy: [covered.id: policy]) == [uncovered]
        )
    }

    private func filter(
        _ stations: [ChargingStation],
        connectors: [ConnectorType] = [],
        minimumPower: Power? = nil,
        exclusions: [ExclusionRule] = [],
        countries: [ChargingSiteID: ISOCountryCode] = [:],
        countryPolicy: [ChargingSiteID: CountryChargingPolicy] = [:],
        asOf arrivalOverride: Date? = nil
    ) -> [ChargingStation] {
        ConstraintFilter.filter(
            stations,
            connectors: connectors,
            minimumPower: minimumPower,
            exclusions: exclusions,
            countries: countries,
            countryPolicy: countryPolicy,
            asOf: arrivalOverride ?? arrival
        )
    }

    private func makeStation(
        mobilityProviders: [OrganizationIdentity] = [],
        connectors: [ConnectorCapability] = [
            ConnectorCapability(connectorType: .ccs, maxPower: .kilowatts(150)),
        ],
        access: AccessRestriction? = .publicAccess,
        hours: OpeningHours? = OpeningHours(availability: .alwaysOpen)
    ) -> ChargingStation {
        let source = ChargingDataObservation.SourceID(raw: "goingelectric")
        return ChargingStation(
            id: ChargingSiteID(rawValue: UUID()),
            coordinate: Coordinate(latitude: 48.1372, longitude: 11.5756),
            operatorIdentity: organization("operator"),
            mobilityProviders: mobilityProviders,
            connectors: connectors,
            accessRestriction: access,
            openingHours: hours,
            observations: [observation(source: source, upstreamID: "station")],
            identity: ChargingSiteIdentity(confidence: .singleSource, mergedFrom: [source])
        )
    }

    private func capability(_ type: ConnectorType, _ kilowatts: Double) -> ConnectorCapability {
        ConnectorCapability(connectorType: type, maxPower: .kilowatts(kilowatts))
    }

    private func organization(
        _ id: String,
        role: OrganizationRole = .chargePointOperator
    ) -> OrganizationIdentity {
        OrganizationIdentity(id: id, displayName: id.capitalized, role: role)
    }

    private func observation(
        source: ChargingDataObservation.SourceID,
        upstreamID: String
    ) -> ChargingDataObservation {
        ChargingDataObservation(
            source: source,
            upstreamStationID: upstreamID,
            fetchedAt: arrival,
            freshness: .fresh,
            detailURL: nil
        )
    }
}
