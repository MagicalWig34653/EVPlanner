import EVApplication
import Testing
@testable import EVChargingAPIClient

@Suite("GoingElectric error classifier")
struct GoingElectricErrorClassifierTests {
    @Test(arguments: [401, 403]) func authResponsesAreCredentialRejected(_ status: Int) {
        guard case .credentialRejected = GoingElectricErrorClassifier.classify(statusCode: status, body: nil) else {
            Issue.record("Expected credentialRejected for HTTP \(status)")
            return
        }
    }

    @Test func rateLimitResponseIsRateLimited() {
        #expect(GoingElectricErrorClassifier.classify(statusCode: 429, body: nil) == .rateLimited)
    }

    @Test(arguments: [500, 503, 418]) func otherFailuresAreProviderFailures(_ status: Int) {
        guard case .providerFailure = GoingElectricErrorClassifier.classify(statusCode: status, body: nil) else {
            Issue.record("Expected providerFailure for HTTP \(status)")
            return
        }
    }
}
