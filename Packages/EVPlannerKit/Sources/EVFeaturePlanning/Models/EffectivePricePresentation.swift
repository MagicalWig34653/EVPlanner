import EVDesignSystem
import EVDomain

/// Shared price-to-string formatting for the two places that display a
/// resolved `EffectivePrice` — the close-zoom map marker pill
/// (`PlanningMapLayer`) and the station detail sheet
/// (`StationDetailSheetView`). Kept in one place so the amount-then-range-
/// then-unavailable precedence can't silently drift between them (review
/// finding: the two views duplicated this logic independently).
public enum EffectivePricePresentation {
    public static func string(for price: EffectivePrice?, unavailable: String) -> String {
        if let amount = price?.amount { return MoneyFormatter().string(from: amount) }
        if let range = price?.range { return MoneyFormatter().string(from: range) }
        return unavailable
    }
}
