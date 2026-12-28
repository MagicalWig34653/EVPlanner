import EVCore

public enum CorridorTiler {
    /// Decomposes a route into ordered, overlapping query boxes for pipeline
    /// stage 5 (`docs/architecture/05-PLANNING-PIPELINE.md`). `maxTileSpan` is
    /// a composition-level constant rather than user input; a non-finite or
    /// non-positive value is therefore a programming error guarded here by an
    /// empty result rather than represented as a thrown domain failure.
    ///
    /// Each returned tile's diagonal span is bounded by `maxTileSpan`, with
    /// two honest exceptions (Codex review, Slice 7 — the second one was
    /// found only after the first fix, in a re-review of the fix itself):
    ///
    /// 1. A single vertex's own `corridorHalfWidth`-expanded point-box can
    ///    itself exceed `maxTileSpan` if the caller configures a half-width
    ///    comparable to (or larger than) the span budget — that vertex's
    ///    tile is then exactly that oversized point-box, since no amount of
    ///    subdividing the *route* can shrink a single point's own required
    ///    coverage.
    /// 2. For a pair of consecutive vertices whose combined box would
    ///    exceed the budget, this subdivides the straight-line segment
    ///    between them (recursive bisection, using the same linear lat/lon
    ///    interpolation `Polyline` already uses, with the same documented
    ///    limitation of not being geodesically exact) until each piece
    ///    fits. Bisection is capped at 20 levels to guarantee termination
    ///    against a pathological, near-antipodal-scale gap; in that
    ///    vanishingly rare case (a single route segment spanning a
    ///    meaningful fraction of Earth's circumference — never produced by
    ///    a real `RouteCandidate` polyline) the resulting tile may still
    ///    exceed `maxTileSpan`, exactly like exception 1, rather than
    ///    looping forever.
    public static func tiles(
        along polyline: Polyline,
        corridorHalfWidth: Distance,
        maxTileSpan: Distance
    ) -> RouteCorridor {
        guard maxTileSpan.meters.isFinite, maxTileSpan.meters > 0 else {
            return RouteCorridor(tiles: [])
        }
        guard let first = polyline.coordinates.first else {
            return RouteCorridor(tiles: [])
        }

        func box(around coordinate: Coordinate) -> BoundingBox {
            BoundingBox(southWest: coordinate, northEast: coordinate)
                .expanded(byMeters: corridorHalfWidth)
        }
        func span(of box: BoundingBox) -> Distance {
            box.southWest.greatCircleDistance(to: box.northEast)
        }

        guard polyline.coordinates.count > 1 else {
            return RouteCorridor(tiles: [box(around: first)])
        }

        var result: [BoundingBox] = []
        var running = box(around: first)
        var previous = first

        func absorb(_ coordinate: Coordinate, depth: Int) {
            let proposed = running.union(box(around: coordinate))
            guard span(of: proposed).meters > maxTileSpan.meters else {
                running = proposed
                previous = coordinate
                return
            }

            let closingWithVertex = box(around: previous).union(box(around: coordinate))
            guard span(of: closingWithVertex).meters > maxTileSpan.meters, depth < 20 else {
                // Either the closing pair already fits, or bisection depth
                // is exhausted (a pathological/near-antipodal input) — close
                // the tile here rather than looping forever.
                result.append(running)
                running = closingWithVertex
                previous = coordinate
                return
            }

            // The segment from `previous` to `coordinate` alone is wider
            // than one tile can hold — bisect it and absorb the halves in
            // order, so no single step ever needs to jump further than the
            // budget allows.
            let midpoint = Coordinate(
                latitude: (previous.latitude + coordinate.latitude) / 2,
                longitude: (previous.longitude + coordinate.longitude) / 2
            )
            absorb(midpoint, depth: depth + 1)
            absorb(coordinate, depth: depth + 1)
        }

        for coordinate in polyline.coordinates.dropFirst() {
            absorb(coordinate, depth: 0)
        }

        result.append(running)
        return RouteCorridor(tiles: result)
    }
}
