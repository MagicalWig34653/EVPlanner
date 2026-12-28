import EVApplication
import Foundation

struct SomeTestError: Error {}

struct FakeSecretProvider: SecretProviding {
    var key: String
    func goingElectricAPIKey() throws -> String { key }
}

struct ThrowingSecretProvider: SecretProviding {
    func goingElectricAPIKey() throws -> String { throw SomeTestError() }
}

final class MutableFakeClock: ClockProviding, @unchecked Sendable {
    // Safe only in these tests: mutation is synchronous between awaits and
    // never concurrent. Production mutable clocks would require isolation.
    var now: Date
    init(now: Date) { self.now = now }
}
