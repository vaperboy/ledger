import Foundation

enum NetMode: String, Sendable { case slow, offline, flaky }

struct NetSimTransport: HTTPTransport {
    private final class Counter: @unchecked Sendable {
        private let lock = NSLock()
        private var n = 0
        func next() -> Int { lock.lock(); defer { lock.unlock() }; n += 1; return n }
    }

    private let inner: any HTTPTransport
    private let mode: NetMode
    private let endsAt: Date?
    private let counter = Counter()

    init(_ inner: any HTTPTransport, _ mode: NetMode, forSeconds: Double = 0) {
        self.inner = inner
        self.mode = mode
        self.endsAt = forSeconds > 0 ? Date().addingTimeInterval(forSeconds) : nil
    }

    func send(_ request: URLRequest) async throws -> (Data, Int) {
        if let endsAt, Date() >= endsAt { return try await inner.send(request) }
        switch mode {
        case .slow:
            await MainActor.run { OnlineLink.force(.slow) }
            try await Task.sleep(nanoseconds: 1_800_000_000)
            return try await inner.send(request)
        case .offline:
            await MainActor.run { OnlineLink.force(.offline) }
            throw URLError(.notConnectedToInternet)
        case .flaky:
            let n = counter.next()
            if n % 2 == 0 { throw URLError(.timedOut) }
            if n % 5 == 0 { return (Data("{\"message\":\"unavailable\"}".utf8), 503) }
            return try await inner.send(request)
        }
    }
}
