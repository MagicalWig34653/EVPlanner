import EVCore

/// Resolves the device's current geographic location.
///
/// Scoped to a single one-shot read (`docs/ui/UI_VISION.md`'s "start = current
/// location" flow, not a live navigation-progress stream — that responsibility
/// stays with `ActiveTripSession`/`NavigationProgress`). Requests authorization
/// if not already determined, matching Core Location's own request/observe
/// pattern behind a single `async throws` call.
public protocol LocationPort: Sendable {
    func currentCoordinate() async throws -> Coordinate
}
