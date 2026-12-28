/// Supplies credentials to adapters without any adapter reading `Bundle`,
/// `ProcessInfo`, or any other configuration source directly — keeps every
/// credential lookup behind one seam that a test can substitute.
public protocol SecretProviding: Sendable {
    func goingElectricAPIKey() throws -> String
}
