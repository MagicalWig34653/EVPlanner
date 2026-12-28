import SwiftUI

/// Semantic colors that adapt to appearance and accessibility settings.
public enum SemanticColor {
    public static let primaryText: Color = .primary
    public static let secondaryText: Color = .secondary
    public static let accent: Color = .accentColor
    public static let surface: Color = .clear
    public static let secondarySurface: Color = Color.primary.opacity(0.06)

    /// Indicates that the route cannot be reached without a charging stop.
    ///
    /// Always pair this color with an SF Symbol and/or a text label. Color alone
    /// does not communicate the state when Differentiate Without Color is enabled;
    /// the redundant cue also preserves meaning under Increase Contrast.
    public static let reachabilityRisk: Color = .red

    // MARK: Charging-station map markers
    //
    // `docs/ui/UI_VISION.md` requires markers to distinguish at least six
    // station categories, and that "Farben dürfen niemals die einzige
    // Informationsquelle sein" — every marker using these pairs a distinct SF
    // Symbol glyph and/or shape with its color (`ChargingStationMarker`),
    // never color alone.
    public static let markerStandard: Color = .blue
    public static let markerPreferredProvider: Color = .accentColor
    public static let markerPlannedStop: Color = .green
    public static let markerRestrictedAccess: Color = .orange
    public static let markerLowDataQuality: Color = .gray
    public static let markerUnknownStatus: Color = .secondary
}
