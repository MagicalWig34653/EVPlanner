import Foundation

struct GoingElectricResponse: Decodable {
    let chargelocations: [GoingElectricStationDTO]

    private enum CodingKeys: String, CodingKey {
        case chargelocations
    }

    init(from decoder: Decoder) throws {
        if let container = try? decoder.container(keyedBy: CodingKeys.self),
           container.contains(.chargelocations) {
            chargelocations = try container.decode([GoingElectricStationDTO].self, forKey: .chargelocations)
            return
        }

        // The documented examples identify `chargelocations` as the wrapper,
        // but accepting a bare array keeps decoding defensive until a live
        // response confirms that top-level shape conclusively.
        chargelocations = try decoder.singleValueContainer().decode([GoingElectricStationDTO].self)
    }
}

struct GoingElectricStationDTO: Decodable {
    let ge_id: String
    let name: String
    let coordinates: Coordinates
    let address: Address?
    let `operator`: String?
    let network: String?
    let url: String?
    let chargepoints: [Chargepoint]
    let openinghours: OpeningHoursDTO?
    let barrierfree: Bool?
    let verified: Bool?

    struct Coordinates: Decodable {
        let lat: Double
        let lng: Double
    }

    struct Address: Decodable {
        let street: String?
        let postcode: String?
        let city: String?
        let country: String?
    }

    struct Chargepoint: Decodable {
        let type: String
        let power: Double?
        let count: Int?
    }

    struct OpeningHoursDTO: Decodable {
        let days: [String: String]?
        let twentyFourSeven: Bool?
        let rawDescription: String?

        enum CodingKeys: String, CodingKey {
            case days
            case twentyFourSeven = "24/7"
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            twentyFourSeven = try container.decodeIfPresent(Bool.self, forKey: .twentyFourSeven)

            if let decodedDays = try? container.decode([String: String].self, forKey: .days) {
                days = decodedDays
                rawDescription = decodedDays
                    .sorted { $0.key < $1.key }
                    .map { "\($0.key): \($0.value)" }
                    .joined(separator: ", ")
            } else {
                days = nil
                rawDescription = try? container.decodeIfPresent(String.self, forKey: .days)
            }
        }
    }

    private enum CodingKeys: String, CodingKey {
        case ge_id
        case name
        case coordinates
        case address
        case `operator`
        case network
        case url
        case chargepoints
        case openinghours
        case barrierfree
        case verified
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let stringID = try? container.decode(String.self, forKey: .ge_id) {
            ge_id = stringID
        } else if let integerID = try? container.decode(Int.self, forKey: .ge_id) {
            ge_id = String(integerID)
        } else {
            throw DecodingError.typeMismatch(
                String.self,
                .init(codingPath: container.codingPath + [CodingKeys.ge_id], debugDescription: "Expected string or integer station ID")
            )
        }
        name = try container.decode(String.self, forKey: .name)
        coordinates = try container.decode(Coordinates.self, forKey: .coordinates)
        // The provider sends `false` for a value it does not have, so an
        // optional field of the wrong type is absent, never a failed response.
        address = try? container.decode(Address.self, forKey: .address)
        `operator` = try? container.decode(String.self, forKey: .operator)
        network = try? container.decode(String.self, forKey: .network)
        url = try? container.decode(String.self, forKey: .url)
        chargepoints = try container.decodeIfPresent([Chargepoint].self, forKey: .chargepoints) ?? []
        openinghours = try? container.decode(OpeningHoursDTO.self, forKey: .openinghours)
        barrierfree = try? container.decode(Bool.self, forKey: .barrierfree)
        verified = try? container.decode(Bool.self, forKey: .verified)
    }
}
