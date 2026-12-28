import EVCore
import Foundation
import Testing
@testable import EVDomain

@Suite("Charging domain types")
struct ChargingDomainTypesTests {
    @Test func unknownAccessAndAvailabilityRemainExplicit() {
        #expect(AccessRestriction.unknown != .publicAccess)
        #expect(OpeningHours.Availability.unknown != .alwaysOpen)

        if case .unknown = AccessRestriction.unknown {
            // Expected explicit unknown state.
        } else {
            Issue.record("AccessRestriction.unknown did not remain unknown")
        }
        if case .unknown = OpeningHours.Availability.unknown {
            // Expected explicit unknown state.
        } else {
            Issue.record("OpeningHours.Availability.unknown did not remain unknown")
        }
    }

    @Test func freshnessBecomesStaleExactlyAtExpiration() {
        let expiration = Date(timeIntervalSince1970: 2_000_000_000)
        #expect(Freshness.at(expiration.addingTimeInterval(-1), expiresAt: expiration) == .fresh)
        #expect(Freshness.at(expiration, expiresAt: expiration) == .stale)
        #expect(Freshness.at(expiration.addingTimeInterval(1), expiresAt: expiration) == .stale)
    }

    @Test func completeChargingStationCodableRoundTrip() throws {
        let source = ChargingDataObservation.SourceID(raw: "goingelectric")
        let station = ChargingStation(
            id: ChargingSiteID(rawValue: UUID(uuidString: "86A59D1D-2904-47B1-BB6C-0FEF89C1680B")!),
            coordinate: Coordinate(latitude: 48.1372, longitude: 11.5756),
            operatorIdentity: OrganizationIdentity(
                id: "operator-1",
                displayName: "Example Charging GmbH",
                role: .chargePointOperator
            ),
            mobilityProviders: [
                OrganizationIdentity(id: "emp-1", displayName: "Example Mobility", role: .mobilityProvider),
            ],
            connectors: [
                ConnectorCapability(connectorType: .ccs, maxPower: .kilowatts(150)),
                ConnectorCapability(connectorType: .type2, maxPower: .kilowatts(22)),
            ],
            accessRestriction: .customersOnly(note: "Parking fee may apply"),
            openingHours: OpeningHours(
                availability: .weekly([
                    .init(weekday: 2, opensAtMinute: 480, closesAtMinute: 1_200),
                    .init(weekday: 3, opensAtMinute: 480, closesAtMinute: 1_200),
                ]),
                rawDescription: "Mon–Tue 08:00–20:00"
            ),
            observations: [
                ChargingDataObservation(
                    source: source,
                    upstreamStationID: "station-42",
                    fetchedAt: Date(timeIntervalSince1970: 1_750_000_000),
                    freshness: .fresh,
                    detailURL: URL(string: "https://example.com/stations/42")!
                ),
            ],
            identity: ChargingSiteIdentity(confidence: .singleSource, mergedFrom: [source])
        )

        let data = try JSONEncoder().encode(station)
        let decoded = try JSONDecoder().decode(ChargingStation.self, from: data)
        #expect(decoded == station)
    }
}
