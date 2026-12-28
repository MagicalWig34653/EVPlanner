import EVCore
import EVApplication
import EVDomain
import Foundation
import Testing
@testable import EVChargingAPIClient

@Suite("GoingElectric station mapper")
struct GoingElectricStationMapperTests {
    @Test func realisticStationsMapProviderFieldsAndUnknowns() throws {
        let response = try JSONDecoder().decode(GoingElectricResponse.self, from: GoingElectricFixtures.wrapped)
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let stations = response.chargelocations.compactMap { mapStation($0, fetchedAt: now, expiresAt: now) }

        #expect(stations.count == 2)
        let first = try #require(stations.first)
        #expect(first.operatorIdentity.displayName == "Munich Energy GmbH")
        #expect(first.operatorIdentity.id == "munich-energy-gmbh")
        #expect(first.connectors.map { $0.connectorType } == [ConnectorType.type2])
        #expect(first.accessRestriction == .unknown)
        #expect(first.openingHours?.availability == .alwaysOpen)
        #expect(first.observations.count == 1)
        #expect(first.observations[0].source.raw == "goingelectric")
        #expect(first.observations[0].upstreamStationID == "999000001")
        #expect(first.observations[0].detailURL?.absoluteString == "https://www.goingelectric.de/stromtankstellen/999000001")
        #expect(stations[1].openingHours == nil)
    }

    @Test func ccsChargepointsMapToTheCCSConnector() throws {
        let json = """
        {"ge_id": 999000004, "name": "Test", "coordinates": {"lat": 48.1, "lng": 11.5}, \
        "chargepoints": [{"type": "CCS", "power": 150}]}
        """
        let dto = try JSONDecoder().decode(GoingElectricStationDTO.self, from: Data(json.utf8))
        let station = try #require(mapStation(dto, fetchedAt: .distantPast, expiresAt: .distantFuture))

        #expect(station.connectors == [ConnectorCapability(connectorType: .ccs, maxPower: .kilowatts(150))])
    }

    @Test(arguments: [("Deutschland", "DE"), ("Österreich", "AT"), ("Schweiz", "CH"), ("Germany", "DE"), ("DE", "DE"), ("Großbritannien", "GB")])
    func providerCountryNameBecomesTheCountryCode(name: String, code: String) throws {
        let json = """
        {"ge_id": 999000004, "name": "Test", "coordinates": {"lat": 48.1, "lng": 11.5}, \
        "address": {"country": "\(name)"}, "chargepoints": []}
        """
        let dto = try JSONDecoder().decode(GoingElectricStationDTO.self, from: Data(json.utf8))

        #expect(mapStation(dto, fetchedAt: .distantPast, expiresAt: .distantFuture)?.country == ISOCountryCode(raw: code))
    }

    @Test func falseInPlaceOfAMissingTextDoesNotDiscardTheResponse() throws {
        // The provider sends `false` for fields a station has no value for.
        let json = """
        {"status": "ok", "chargelocations": [{"ge_id": 999000004, "name": "Test", "coordinates": {"lat": 48.1, "lng": 11.5}, \
        "network": false, "url": false, "operator": false, "address": false, "openinghours": false, \
        "chargepoints": [{"type": "CCS", "power": 150}]}]}
        """
        let response = try JSONDecoder().decode(GoingElectricResponse.self, from: Data(json.utf8))

        #expect(response.chargelocations.count == 1)
        #expect(response.chargelocations.first?.network == nil)
        #expect(response.chargelocations.first?.operator == nil)
    }

    @Test func invalidCoordinateIsRejected() throws {
        let dto = try JSONDecoder().decode(GoingElectricStationDTO.self, from: GoingElectricFixtures.invalidCoordinate)
        #expect(mapStation(dto, fetchedAt: .distantPast, expiresAt: .distantFuture) == nil)
    }

    @Test func integerStationIDDecodesAsString() throws {
        let response = try JSONDecoder().decode(GoingElectricResponse.self, from: GoingElectricFixtures.bareArray)
        #expect(response.chargelocations.first?.ge_id == "999000003")
    }

    @Test(arguments: [
        "javascript:alert(1)",
        "http://www.goingelectric.de/stromtankstellen/999000001",
        "file:///etc/passwd",
    ])
    func nonHTTPSDetailURLsAreRejected(_ urlString: String) throws {
        // Regression test for a Codex review finding: detailURL(from:)
        // previously accepted any scheme+host, including javascript:// —
        // dangerous once a future UI opens this as a clickable link.
        let json = """
        {"ge_id": 999000004, "name": "Test", "coordinates": {"lat": 48.1, "lng": 11.5}, \
        "chargepoints": [], "url": "\(urlString)"}
        """
        let dto = try JSONDecoder().decode(GoingElectricStationDTO.self, from: Data(json.utf8))
        let station = mapStation(dto, fetchedAt: .distantPast, expiresAt: .distantFuture)
        #expect(station?.observations.first?.detailURL == nil)
    }

    @Test func protocolRelativeDetailURLIsUpgradedToHTTPS() throws {
        let json = """
        {"ge_id": 999000004, "name": "Test", "coordinates": {"lat": 48.1, "lng": 11.5}, \
        "chargepoints": [], "url": "//www.goingelectric.de/stromtankstellen/999000004"}
        """
        let dto = try JSONDecoder().decode(GoingElectricStationDTO.self, from: Data(json.utf8))
        let station = mapStation(dto, fetchedAt: .distantPast, expiresAt: .distantFuture)
        #expect(station?.observations.first?.detailURL?.scheme == "https")
    }
}
