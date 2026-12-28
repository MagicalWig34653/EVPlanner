import EVApplication
import EVCore
import Foundation
import Testing
@testable import EVMapKitAdapters

@Suite("Directions response mapper")
struct DirectionsResponseMapperTests {
    @Test func mapsSingleRouteUsingInjectedIDFactory() throws {
        let expectedID = candidateID(1)
        let candidates = try mapDirectionsResponse(
            DirectionsFixtures.singleRoute(),
            makeCandidateID: { expectedID }
        )

        let candidate = try #require(candidates.first)
        #expect(candidates.count == 1)
        #expect(candidate.id == expectedID)
        #expect(candidate.trafficAware)
        #expect(!candidate.segments.isEmpty)
    }

    @Test func mapsAlternativesWithDistinctInjectedIDsInOrder() throws {
        let ids = [candidateID(1), candidateID(2)]
        let sequence = CandidateIDSequence(ids)

        let candidates = try mapDirectionsResponse(
            DirectionsFixtures.twoAlternatives,
            makeCandidateID: { sequence.next() }
        )

        #expect(candidates.map(\.id) == ids)
        #expect(sequence.consumedCount == 2)
    }

    @Test func emptyRoutesThrowsNoRouteFound() {
        #expect(throws: DirectionsError.noRouteFound) {
            try mapDirectionsResponse(DirectionsFixtures.empty, makeCandidateID: { candidateID(1) })
        }
    }

    @Test(arguments: [DirectionsFixtures.invalidPolyline, DirectionsFixtures.invalidDistance])
    func invalidRouteThrowsInvalidResponse(_ fixture: DirectionsResponseDTO) {
        do {
            _ = try mapDirectionsResponse(fixture, makeCandidateID: { candidateID(1) })
            Issue.record("Expected invalidResponse")
        } catch DirectionsError.invalidResponse {
            // Expected; message text is intentionally not contractual.
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
    }
}

func candidateID(_ value: UInt8) -> RouteCandidateID {
    RouteCandidateID(rawValue: UUID(uuid: (value, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)))
}

final class CandidateIDSequence: @unchecked Sendable {
    private let lock = NSLock()
    private let ids: [RouteCandidateID]
    private var index = 0

    init(_ ids: [RouteCandidateID]) {
        self.ids = ids
    }

    func next() -> RouteCandidateID {
        lock.withLock {
            defer { index += 1 }
            return ids[index]
        }
    }

    var consumedCount: Int {
        lock.withLock { index }
    }
}
