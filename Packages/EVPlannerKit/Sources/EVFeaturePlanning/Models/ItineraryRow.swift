import EVCore
import EVDomain

/// View data for one complete route candidate in the planning itinerary.
///
/// Charging segments are deliberately absent until charging-stop planning is
/// introduced in Slice 8. `envelope.outcome` communicates whether a stop would
/// be required without inventing a charging station.
public struct RouteEnergyPreviewRow: Sendable, Identifiable, Equatable {
    public let id: RouteCandidateID
    public let candidate: RouteCandidate
    public let envelope: ReachabilityEnvelope
    public let totalDistance: Distance
    public let totalEnergyConsumed: Energy

    public init(candidate: RouteCandidate, envelope: ReachabilityEnvelope) {
        self.id = candidate.id
        self.candidate = candidate
        self.envelope = envelope
        self.totalDistance = candidate.segments.reduce(.zero) { partialResult, segment in
            partialResult + segment.distance
        }
        self.totalEnergyConsumed = candidate.segments.reduce(.zero) { partialResult, segment in
            partialResult + (segment.energyEstimate?.consumed ?? .zero)
        }
    }
}
