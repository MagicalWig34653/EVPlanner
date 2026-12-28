/// Bridges Swift's `Duration` (attosecond-precision components) to a plain
/// `Double` of seconds for the simple energy/power arithmetic the unit types
/// below need. Kept in `EVCore` so every unit type can share it without each
/// reimplementing the component math.
public extension Duration {
    var seconds: Double {
        Double(components.seconds) + Double(components.attoseconds) / 1e18
    }
}
