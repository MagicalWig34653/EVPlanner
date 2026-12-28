import EVApplication
import EVCore
import EVDomain
import Foundation

public struct GoingElectricClient: ChargingStationPort {
    private let transport: any HTTPTransport
    private let secrets: any SecretProviding
    private let clock: any ClockProviding

    public init(secrets: any SecretProviding, clock: any ClockProviding) {
        self.init(transport: URLSessionHTTPTransport(), secrets: secrets, clock: clock)
    }

    init(transport: any HTTPTransport, secrets: any SecretProviding, clock: any ClockProviding) {
        self.transport = transport
        self.secrets = secrets
        self.clock = clock
    }

    public func stations(
        inCorridor corridor: RouteCorridor,
        connectors: [ConnectorType]
    ) async throws -> [ChargingStation] {
        guard !corridor.tiles.isEmpty else { return [] }
        let key = try apiKey()
        let pageSize = 500
        let maximumPagesPerTile = 10
        var merged: [ChargingStation] = []

        for tile in corridor.tiles {
            var fetchedCount = 0
            for pageIndex in 0..<maximumPagesPerTile {
                // GoingElectric documents `startkey` but not its continuation
                // semantics. Until the provider specifies otherwise, interpret
                // it as the zero-based result offset already fetched per tile.
                let startKey = pageIndex == 0 ? nil : fetchedCount
                let request = try makeRequest(
                    key: key,
                    tile: tile,
                    connectors: connectors,
                    startKey: startKey
                )
                let page = try await fetchPage(request)
                merged.append(contentsOf: page.stations)
                fetchedCount += page.rawCount
                if page.rawCount < pageSize { break }
            }
        }

        return deduplicatedByObservation(merged)
    }

    public func stations(
        nearby coordinate: Coordinate,
        radius: Distance,
        connectors: [ConnectorType]
    ) async throws -> [ChargingStation] {
        // Rejected before any network request is attempted — a Codex review
        // found an invalid coordinate or a non-finite/non-positive radius
        // was previously passed straight through, where `Int(ceil(radius
        // .kilometers))` could trap on a non-finite Double. A second review
        // found the finite-but-astronomically-large case still trapped
        // (e.g. radius: .meters(1e30) is finite and positive but its
        // ceil(kilometers) exceeds Int's representable range) — the upper
        // bound below closes that, and is also the semantically correct
        // rejection: no real "nearby stations" search needs a radius larger
        // than Earth's circumference.
        let maxSearchRadiusMeters = 20_000_000.0
        guard coordinate.isValid else {
            throw ChargingStationError.invalidRequest("coordinate is not a valid latitude/longitude")
        }
        guard radius.meters.isFinite, radius.meters > 0, radius.meters <= maxSearchRadiusMeters else {
            throw ChargingStationError.invalidRequest("radius must be finite, positive, and at most \(maxSearchRadiusMeters) meters")
        }

        let key = try apiKey()

        let request = try makeRequest(
            key: key,
            coordinate: coordinate,
            radius: radius,
            connectors: connectors
        )
        return try await fetchPage(request).stations
    }

    public func station(id upstreamID: String) async throws -> ChargingStation? {
        throw ChargingStationError.providerFailure(
            "GoingElectric has no documented single-station lookup endpoint; call stations(nearby:) and filter by upstream ID instead"
        )
    }
}

private extension GoingElectricClient {
    struct Page {
        let stations: [ChargingStation]
        let rawCount: Int
    }

    struct ObservationKey: Hashable {
        let source: ChargingDataObservation.SourceID
        let upstreamStationID: String
    }

    func apiKey() throws -> String {
        let key: String
        do {
            key = try secrets.goingElectricAPIKey()
        } catch {
            throw ChargingStationError.missingAPIKey
        }
        guard !key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ChargingStationError.missingAPIKey
        }
        return key
    }

    func fetchPage(_ request: URLRequest) async throws -> Page {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await transport.data(for: request)
        } catch let error as URLError {
            throw ChargingStationError.transportFailure("URLError.\(error.code.rawValue)")
        } catch {
            // Do not reflect an arbitrary transport error: a transport may
            // embed the query URL, including its API key, in its description.
            throw ChargingStationError.transportFailure("Unexpected transport error")
        }

        guard let httpResponse = response as? HTTPURLResponse else {
            throw ChargingStationError.transportFailure("Non-HTTP response")
        }
        guard (200..<300).contains(httpResponse.statusCode) else {
            throw GoingElectricErrorClassifier.classify(statusCode: httpResponse.statusCode, body: data)
        }

        let decoded: GoingElectricResponse
        do {
            decoded = try JSONDecoder().decode(GoingElectricResponse.self, from: data)
        } catch {
            throw ChargingStationError.malformedResponse(String(describing: error))
        }

        let fetchedAt = clock.now
        // Expiry and TTL policy belong to the cache layer. The mapper receives
        // the fetch instant for both values and records this network result as fresh.
        let stations = decoded.chargelocations.compactMap {
            mapStation($0, fetchedAt: fetchedAt, expiresAt: fetchedAt)
        }
        return Page(stations: stations, rawCount: decoded.chargelocations.count)
    }

    func makeRequest(
        key: String,
        coordinate: Coordinate,
        radius: Distance,
        connectors: [ConnectorType]
    ) throws -> URLRequest {
        var components = URLComponents(string: "https://api.goingelectric.de/chargepoints/")
        var items = [
            URLQueryItem(name: "key", value: key),
            URLQueryItem(name: "lat", value: String(coordinate.latitude)),
            URLQueryItem(name: "lng", value: String(coordinate.longitude)),
            URLQueryItem(name: "radius", value: String(Int(ceil(radius.kilometers)))),
        ]
        let plugs = connectors.compactMap(goingElectricPlugName)
        if !plugs.isEmpty {
            items.append(URLQueryItem(name: "plugs", value: plugs.joined(separator: ",")))
        }
        components?.queryItems = items
        guard let url = components?.url else {
            throw ChargingStationError.providerFailure("Could not construct GoingElectric request URL")
        }
        return URLRequest(url: url)
    }

    func makeRequest(
        key: String,
        tile: BoundingBox,
        connectors: [ConnectorType],
        startKey: Int?
    ) throws -> URLRequest {
        var components = URLComponents(string: "https://api.goingelectric.de/chargepoints/")
        var items = [
            URLQueryItem(name: "key", value: key),
            URLQueryItem(name: "sw_lat", value: String(tile.southWest.latitude)),
            URLQueryItem(name: "sw_lng", value: String(tile.southWest.longitude)),
            URLQueryItem(name: "ne_lat", value: String(tile.northEast.latitude)),
            URLQueryItem(name: "ne_lng", value: String(tile.northEast.longitude)),
        ]
        let plugs = connectors.compactMap(goingElectricPlugName)
        if !plugs.isEmpty {
            items.append(URLQueryItem(name: "plugs", value: plugs.joined(separator: ",")))
        }
        if let startKey {
            items.append(URLQueryItem(name: "startkey", value: String(startKey)))
        }
        components?.queryItems = items
        guard let url = components?.url else {
            throw ChargingStationError.providerFailure("Could not construct GoingElectric request URL")
        }
        return URLRequest(url: url)
    }

    func deduplicatedByObservation(_ stations: [ChargingStation]) -> [ChargingStation] {
        var seen = Set<ObservationKey>()
        return stations.filter { station in
            let keys = station.observations.map {
                ObservationKey(source: $0.source, upstreamStationID: $0.upstreamStationID)
            }
            guard !keys.contains(where: { seen.contains($0) }) else { return false }
            seen.formUnion(keys)
            return true
        }
    }

    func goingElectricPlugName(for type: ConnectorType) -> String? {
        switch type {
        case .ccs: "CCS"
        case .type2: "Typ2"
        case .chademo: "CHAdeMO"
        case .nacs: nil
        }
    }
}
