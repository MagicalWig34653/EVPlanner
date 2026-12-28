/// The map's base rendering style, per `docs/ui/UI_VISION.md`'s "Kartenmodus-
/// Auswahl für mindestens: Standard / Satellit-Hybrid / Verkehr" — traffic is
/// modeled as `MapPreferences.showsTraffic`, orthogonal to the base style
/// (`MKMapConfiguration.imagery` has no traffic overlay at all, so "traffic"
/// cannot itself be a third `MapDisplayMode` case).
public enum MapDisplayMode: String, Sendable, Codable, CaseIterable {
    case standard
    case hybrid
}
