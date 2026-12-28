/// Deterministic xorshift64 generator so property-based tests are
/// reproducible without pulling in an external QuickCheck-style dependency
/// (`docs/Architecture/07-TESTING-STRATEGY.md`).
struct SeededRandomNumberGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed == 0 ? 0x9E3779B97F4A7C15 : seed
    }

    mutating func next() -> UInt64 {
        state ^= state << 13
        state ^= state >> 7
        state ^= state << 17
        return state
    }
}

extension SeededRandomNumberGenerator {
    mutating func double(in range: ClosedRange<Double>) -> Double {
        Double.random(in: range, using: &self)
    }
}
