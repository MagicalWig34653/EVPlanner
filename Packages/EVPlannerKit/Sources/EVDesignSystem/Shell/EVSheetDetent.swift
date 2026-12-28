import SwiftUI

/// Named sheet heights for the map-first shell's bottom sheet
/// (`docs/ui/UI_VISION.md`'s three "Bottom Sheet" states), mapped to
/// `PresentationDetent`. `PresentationDetent`/`.presentationDetents` are
/// available on macOS 26 as well as iOS 26 (ADR-0025's floor), so this type
/// needs no platform gating.
public enum EVSheetDetent: CaseIterable, Sendable, Hashable {
    /// Browsing: search field and quick destinations; also the compact
    /// active-navigation summary. 220 points keeps both browse rows visible.
    case compact
    /// State 2: route summary with the primary "Go" action.
    case medium
    /// State 3: full route editing (stops, alternatives, provider/tariff rules).
    case expanded

    public var presentationDetent: PresentationDetent {
        switch self {
        case .compact: .height(220)
        case .medium: .medium
        case .expanded: .large
        }
    }
}
