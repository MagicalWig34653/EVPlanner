import EVCore

/// Trip-level planning constraints. `reserve` is Slice 2's original field;
/// `minimumStationPower` and `exclusions` were added in Slice 7 once
/// `ConstraintFilter` (`docs/architecture/05-PLANNING-PIPELINE.md` stage 7)
/// needed somewhere to source them from. Country-scoped provider preferences
/// and amenity requirements remain out of scope until the slices that
/// introduce the types they reference (Provider Policy: Slice 9; Amenities:
/// Slice 12).
public struct PlannerConstraint: Sendable, Codable, Hashable {
    /// Never-go-below-this margin for this specific plan; may override
    /// `VehicleProfile.defaultReserve`.
    public var reserve: StateOfCharge

    /// Minimum acceptable connector power for a candidate charging stop, if
    /// any. `nil` means no minimum — `ConstraintFilter` treats that as
    /// "always passes," never as "reject everything."
    public var minimumStationPower: Power?

    /// Global- and country-scoped provider exclusions. `ConstraintFilter`
    /// only evaluates `.global`-scoped entries this slice; `.country`-scoped
    /// entries are accepted and stored but inert until Slice 9's
    /// `CountryPolicyResolver` exists to resolve a station's country.
    public var exclusions: [ExclusionRule]

    public init(
        reserve: StateOfCharge,
        minimumStationPower: Power? = nil,
        exclusions: [ExclusionRule] = []
    ) {
        self.reserve = reserve
        self.minimumStationPower = minimumStationPower
        self.exclusions = exclusions
    }

    private enum CodingKeys: String, CodingKey {
        case reserve, minimumStationPower, exclusions
    }

    /// Custom decode so a `TripPlanRevisionPayloadV1` encoded before Slice 7
    /// (missing these two keys entirely) still decodes successfully, with
    /// `minimumStationPower: nil` and `exclusions: []` — the same meaning
    /// this type's own memberwise `init` defaults to. No
    /// `TripPlanRevisionPayload` schema-version bump is needed because this
    /// keeps old encoded data decodable, not just new data.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        reserve = try container.decode(StateOfCharge.self, forKey: .reserve)
        minimumStationPower = try container.decodeIfPresent(Power.self, forKey: .minimumStationPower)
        exclusions = try container.decodeIfPresent([ExclusionRule].self, forKey: .exclusions) ?? []
    }
}
