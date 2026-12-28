import EVApplication
import Foundation

enum GoingElectricErrorClassifier {
    /// Classifies a failed HTTP response into a ChargingStationError.
    ///
    /// Per ADR-0019 section 7, GoingElectric's documented signature for a
    /// globally revoked or rotated credential is not yet confirmed. Every
    /// auth-shaped failure is therefore an ordinary per-request denial. This
    /// is the sole extension point for a future, provider-confirmed signature:
    /// add one specific `.credentialRevoked` branch without widening 401/403.
    static func classify(statusCode: Int, body: Data?) -> ChargingStationError {
        switch statusCode {
        case 401, 403:
            .credentialRejected("HTTP \(statusCode)")
        case 429:
            .rateLimited
        default:
            .providerFailure("HTTP \(statusCode)")
        }
    }
}
