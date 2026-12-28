import Foundation

protocol HTTPTransport: Sendable {
    func data(for request: URLRequest) async throws -> (Data, URLResponse)
}

struct URLSessionHTTPTransport: HTTPTransport {
    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        // The production transport contacts GoingElectric directly. No proxy or
        // intermediary host participates in credential handling (ADR-0019).
        try await URLSession.shared.data(for: request)
    }
}
