import Foundation

/// An ordered sequence of geographic coordinates describing a path.
public struct Polyline: Sendable, Codable, Hashable {
    public let coordinates: [Coordinate]

    public init(coordinates: [Coordinate]) {
        self.coordinates = coordinates
    }

    public var isEmpty: Bool { coordinates.isEmpty }

    /// The geometric length obtained by summing great-circle distances between
    /// consecutive coordinates, not a routing provider's reported distance.
    public var geometricLength: Distance {
        guard coordinates.count > 1 else { return .zero }

        return zip(coordinates, coordinates.dropFirst()).reduce(.zero) { length, pair in
            length + pair.0.greatCircleDistance(to: pair.1)
        }
    }

    /// Running geometric distances from the first coordinate to each coordinate.
    /// Empty for a polyline containing fewer than two coordinates.
    public var cumulativeLengths: [Distance] {
        guard coordinates.count > 1 else { return [] }

        var result: [Distance] = [.zero]
        result.reserveCapacity(coordinates.count)
        for index in 1..<coordinates.count {
            result.append(
                result[index - 1]
                    + coordinates[index - 1].greatCircleDistance(to: coordinates[index])
            )
        }
        return result
    }

    /// Returns the portion between two geometric distances along the path.
    /// Inputs are clamped to the path, and reversed inputs collapse at the
    /// clamped `from` distance.
    ///
    /// Cut points use linear latitude/longitude interpolation. This is accurate
    /// to well under a meter at typical MapKit polyline vertex density, but is
    /// not great-circle or rhumb-line interpolation and is incorrect across the
    /// antimeridian. `greatCircleDistance(to:)` itself is antimeridian-safe.
    public func slice(from: Distance, to: Distance) -> Polyline {
        guard coordinates.count > 1 else { return self }

        let cumulative = cumulativeLengths
        let total = cumulative[cumulative.count - 1].meters
        let start = min(max(from.meters, 0), total)
        let end = max(start, min(max(to.meters, 0), total))

        if total == 0 { return self }

        var result = [coordinate(at: start, cumulativeLengths: cumulative)]
        for index in 1..<(coordinates.count - 1) {
            let distance = cumulative[index].meters
            if distance > start && distance < end {
                result.append(coordinates[index])
            }
        }

        let endCoordinate = coordinate(at: end, cumulativeLengths: cumulative)
        if result.last != endCoordinate {
            result.append(endCoordinate)
        }
        return Polyline(coordinates: result)
    }

    /// Splits the path into equal geometric-length pieces.
    ///
    /// Returns an empty array for a path with fewer than two coordinates and at
    /// least one piece otherwise. A non-positive interval yields the whole path.
    public func split(everyGeometricDistance interval: Distance) -> [Polyline] {
        guard coordinates.count > 1 else { return [] }

        let total = geometricLength.meters
        guard total > 0, interval.meters > 0, interval.meters.isFinite else {
            return [self]
        }

        // A finite-but-tiny `interval` relative to `total` can push this
        // ratio far beyond Int's representable range, where a bare
        // `Int(ceil(...))` traps (Codex review finding). Clamping the
        // ceil'd Double before converting keeps this public API safe for
        // any finite, positive interval and bounds worst-case output size.
        let rawPieceCount = (total / interval.meters).rounded(.up)
        let maxPieceCount = 1_000_000.0
        let pieceCount = rawPieceCount.isFinite
            ? Int(min(max(rawPieceCount, 1), maxPieceCount))
            : Int(maxPieceCount)
        let pieceLength = total / Double(pieceCount)
        return (0..<pieceCount).map { index in
            slice(
                from: .meters(Double(index) * pieceLength),
                to: .meters(Double(index + 1) * pieceLength)
            )
        }
    }

    private func coordinate(
        at distance: Double,
        cumulativeLengths: [Distance]
    ) -> Coordinate {
        if distance <= 0 { return coordinates[0] }
        if distance >= cumulativeLengths[cumulativeLengths.count - 1].meters {
            return coordinates[coordinates.count - 1]
        }

        for index in 1..<cumulativeLengths.count {
            let segmentEnd = cumulativeLengths[index].meters
            guard distance <= segmentEnd else { continue }

            let segmentStart = cumulativeLengths[index - 1].meters
            let segmentLength = segmentEnd - segmentStart
            guard segmentLength > 0 else { return coordinates[index] }

            let fraction = (distance - segmentStart) / segmentLength
            let start = coordinates[index - 1]
            let end = coordinates[index]
            return Coordinate(
                latitude: start.latitude + (end.latitude - start.latitude) * fraction,
                longitude: start.longitude + (end.longitude - start.longitude) * fraction
            )
        }

        return coordinates[coordinates.count - 1]
    }
}
