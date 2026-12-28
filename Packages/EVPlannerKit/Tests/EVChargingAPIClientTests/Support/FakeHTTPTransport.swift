@testable import EVChargingAPIClient
import Foundation

actor FakeHTTPTransport: HTTPTransport {
    private(set) var capturedRequests: [URLRequest] = []
    private let responses: [Result<(Data, URLResponse), Error>]
    private var index = 0

    init(responses: [Result<(Data, URLResponse), Error>]) {
        self.responses = responses
    }

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        capturedRequests.append(request)
        defer { index += 1 }
        guard index < responses.count else { throw URLError(.unknown) }
        return try responses[index].get()
    }
}

func httpResponse(url: URL, statusCode: Int) -> URLResponse {
    HTTPURLResponse(url: url, statusCode: statusCode, httpVersion: nil, headerFields: nil)!
}
