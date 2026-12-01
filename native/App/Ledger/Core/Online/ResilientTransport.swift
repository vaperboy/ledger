import Foundation

struct ResilientTransport: HTTPTransport {
    let base: any HTTPTransport

    func send(_ request: URLRequest) async throws -> (Data, Int) {
        try await base.send(request)
    }
}
