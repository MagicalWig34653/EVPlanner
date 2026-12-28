import SwiftUI

/// `accessibilityReduceMotion`-aware animation constants for the map-first
/// shell (`docs/ui/UI_VISION.md`: "flüssige Systemanimationen"). Callers pass
/// the environment's current `reduceMotion` value explicitly rather than this
/// enum reading `@Environment` itself, since it is a plain namespace, not a
/// view.
public enum Motion {
    /// Sheet-detent and stage transitions (`MapShellModel.Stage` changes).
    public static func sheetTransition(reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : .spring(response: 0.45, dampingFraction: 0.86)
    }

    /// Smaller in-place state changes (marker selection, badge/value updates).
    public static func stateChange(reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : .easeInOut(duration: 0.25)
    }
}
