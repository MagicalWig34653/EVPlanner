public struct OptimizationProfile: Sendable, Codable, Hashable, Identifiable {
    public struct Weights: Sendable, Codable, Hashable {
        public var drivingTime: Double
        public var chargingTime: Double
        public var monetaryCost: Double
        public var detourDistance: Double
        public var reliabilityRisk: Double
        public var providerPreference: Double
        public var amenityFit: Double

        public init(drivingTime: Double, chargingTime: Double, monetaryCost: Double, detourDistance: Double, reliabilityRisk: Double, providerPreference: Double, amenityFit: Double) {
            self.drivingTime = drivingTime
            self.chargingTime = chargingTime
            self.monetaryCost = monetaryCost
            self.detourDistance = detourDistance
            self.reliabilityRisk = reliabilityRisk
            self.providerPreference = providerPreference
            self.amenityFit = amenityFit
        }
    }

    public struct NormalizationBounds: Sendable, Codable, Hashable {
        public var maxDrivingTimeSeconds: Double
        public var maxChargingTimeSeconds: Double
        public var maxMonetaryCost: Double
        public var maxDetourMeters: Double

        public init(maxDrivingTimeSeconds: Double, maxChargingTimeSeconds: Double, maxMonetaryCost: Double, maxDetourMeters: Double) {
            self.maxDrivingTimeSeconds = maxDrivingTimeSeconds
            self.maxChargingTimeSeconds = maxChargingTimeSeconds
            self.maxMonetaryCost = maxMonetaryCost
            self.maxDetourMeters = maxDetourMeters
        }
    }

    public let id: String
    public let version: Int
    public let name: String
    public let weights: Weights
    public let normalizationBounds: NormalizationBounds

    public init(id: String, version: Int, name: String, weights: Weights, normalizationBounds: NormalizationBounds) {
        self.id = id
        self.version = version
        self.name = name
        self.weights = weights
        self.normalizationBounds = normalizationBounds
    }
}

public extension OptimizationProfile {
    static let fastest = make(id: "fastest", name: "Fastest", weights: .init(drivingTime: 1, chargingTime: 0.7, monetaryCost: 0.1, detourDistance: 0.3, reliabilityRisk: 0.2, providerPreference: 0.1, amenityFit: 0.1))
    static let cheapest = make(id: "cheapest", name: "Cheapest", weights: .init(drivingTime: 0.2, chargingTime: 0.3, monetaryCost: 1, detourDistance: 0.3, reliabilityRisk: 0.3, providerPreference: 0.2, amenityFit: 0.1))
    static let balanced = make(id: "balanced", name: "Balanced", weights: .init(drivingTime: 0.5, chargingTime: 0.5, monetaryCost: 0.5, detourDistance: 0.5, reliabilityRisk: 0.5, providerPreference: 0.5, amenityFit: 0.5))
    static let fewestStops = make(id: "fewestStops", name: "Fewest Stops", weights: .init(drivingTime: 0.2, chargingTime: 0.8, monetaryCost: 0.2, detourDistance: 1, reliabilityRisk: 0.3, providerPreference: 0.2, amenityFit: 0.1))

    private static func make(id: String, name: String, weights: Weights) -> OptimizationProfile {
        // Fifty major currency units is the shared per-stop transition
        // ceiling used to normalize real resolved prices. Keeping this bound
        // uniform makes the profiles differ only through their monetary-cost
        // weights, just as their time and detour bounds are uniform.
        OptimizationProfile(
            id: id,
            version: 1,
            name: name,
            weights: weights,
            normalizationBounds: .init(maxDrivingTimeSeconds: 3_600, maxChargingTimeSeconds: 3_600, maxMonetaryCost: 50, maxDetourMeters: 20_000)
        )
    }
}
