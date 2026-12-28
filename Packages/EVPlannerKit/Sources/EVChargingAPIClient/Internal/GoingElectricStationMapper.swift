import EVCore
import EVDomain
import Foundation

func mapStation(
    _ dto: GoingElectricStationDTO,
    fetchedAt: Date,
    expiresAt: Date
) -> ChargingStation? {
    let coordinate = Coordinate(latitude: dto.coordinates.lat, longitude: dto.coordinates.lng)
    guard coordinate.isValid else { return nil }

    let source = ChargingDataObservation.SourceID(raw: "goingelectric")
    let observation = ChargingDataObservation(
        source: source,
        upstreamStationID: dto.ge_id,
        fetchedAt: fetchedAt,
        freshness: .fresh,
        detailURL: detailURL(from: dto.url)
    )

    // GoingElectric's opaque ge_id is deliberately retained on the observation;
    // it is not a UUID and must never be used as this app's local site identity.
    return ChargingStation(
        id: ChargingSiteID(),
        coordinate: coordinate,
        operatorIdentity: operatorIdentity(from: dto.operator),
        // The confirmed wire schema exposes no roaming or MSP identities.
        mobilityProviders: [],
        connectors: dto.chargepoints.compactMap(mapConnector),
        // GoingElectric publishes no access-restriction field, so guessing
        // public/customer/restricted access would misrepresent the source.
        accessRestriction: .unknown,
        openingHours: mapOpeningHours(dto.openinghours),
        observations: [observation],
        identity: ChargingSiteIdentity(confidence: .singleSource, mergedFrom: [source]),
        country: dto.address?.country.flatMap { countryCodesByName[$0] }
    )
}

/// The provider states the country as a German or English name, or as its code.
private let countryCodesByName: [String: ISOCountryCode] = {
    // Common names that differ from the system's own.
    var codes: [String: ISOCountryCode] = [
        "Großbritannien": ISOCountryCode(raw: "GB"),
        "Tschechische Republik": ISOCountryCode(raw: "CZ"),
    ]
    for locale in [Locale(identifier: "de_DE"), Locale(identifier: "en_US")] {
        for region in Locale.Region.isoRegions where region.identifier.count == 2 {
            codes[region.identifier] = ISOCountryCode(raw: region.identifier)
            if let name = locale.localizedString(forRegionCode: region.identifier) {
                codes[name] = ISOCountryCode(raw: region.identifier)
            }
        }
    }
    return codes
}()

private func operatorIdentity(from displayName: String?) -> OrganizationIdentity {
    guard let displayName, !displayName.isEmpty else {
        return OrganizationIdentity(id: "unknown", displayName: "Unknown operator", role: .chargePointOperator)
    }
    let slug = displayName.lowercased().unicodeScalars.reduce(into: "") { result, scalar in
        if CharacterSet.alphanumerics.contains(scalar) {
            result.unicodeScalars.append(scalar)
        } else if result.last != "-" {
            result.append("-")
        }
    }.trimmingCharacters(in: CharacterSet(charactersIn: "-"))
    return OrganizationIdentity(
        id: slug.isEmpty ? "unknown" : slug,
        displayName: displayName,
        role: .chargePointOperator
    )
}

private func mapConnector(_ dto: GoingElectricStationDTO.Chargepoint) -> ConnectorCapability? {
    guard let power = dto.power else { return nil }
    let type: ConnectorType
    switch dto.type {
    case "CCS": type = .ccs
    case "Typ2": type = .type2
    case "CHAdeMO": type = .chademo
    default: return nil
    }
    return ConnectorCapability(connectorType: type, maxPower: .kilowatts(power))
}

private func mapOpeningHours(_ dto: GoingElectricStationDTO.OpeningHoursDTO?) -> OpeningHours? {
    guard let dto else { return nil }
    if dto.twentyFourSeven == true {
        return OpeningHours(availability: .alwaysOpen)
    }
    // `days` is retained only as human-readable source text; its unconfirmed
    // shape is intentionally not interpreted as a weekly schedule.
    return OpeningHours(availability: .unknown, rawDescription: dto.rawDescription)
}

private func detailURL(from value: String?) -> URL? {
    guard let value, !value.isEmpty else { return nil }
    // Restricted to https (GoingElectric's own protocol-relative links are
    // upgraded to it) — this becomes a clickable attribution link a future
    // UI opens via openURL; a Codex review found the prior version accepted
    // any scheme+host, including javascript:// and similar.
    if value.hasPrefix("//") { return URL(string: "https:\(value)") }
    guard let url = URL(string: value), url.scheme?.lowercased() == "https", url.host != nil else { return nil }
    return url
}
