import XCTest
import OnlineLogic
@testable import Ledger

private final class ScriptedTransport: HTTPTransport, @unchecked Sendable {
    private let lock = NSLock()
    private var script: [Result<HTTPReply, Error>]
    private(set) var seen: [URLRequest] = []

    init(_ script: [Result<HTTPReply, Error>]) { self.script = script }

    func send(_ request: URLRequest) async throws -> (Data, Int) {
        let r: HTTPReply = try await reply(request)
        return (r.data, r.status)
    }

    func reply(_ request: URLRequest) async throws -> HTTPReply {
        let next: Result<HTTPReply, Error> = lock.withLock {
            seen.append(request)
            return script.isEmpty ? .failure(URLError(.timedOut)) : script.removeFirst()
        }
        return try next.get()
    }
}

private final class DelayLog: @unchecked Sendable {
    private let lock = NSLock()
    private var values: [Double] = []
    var all: [Double] { lock.withLock { values } }
    func add(_ d: Double) { lock.withLock { values.append(d) } }
}

private func answer(_ status: Int, retryAfter: Double? = nil) -> Result<HTTPReply, Error> {
    .success(HTTPReply(data: Data("{}".utf8), status: status, retryAfter: retryAfter))
}

private func request(_ method: String, path: String, headers: [String: String] = [:]) -> URLRequest {
    var r = URLRequest(url: URL(string: "https://example.test" + path)!)
    r.httpMethod = method
    for (k, v) in headers { r.setValue(v, forHTTPHeaderField: k) }
    return r
}

private let quietSink = OnlineLinkSink(observe: { _ in }, sample: { _, _, _ in })

final class ResilientTransportTests: XCTestCase {
    private func make(_ base: ScriptedTransport, _ log: DelayLog) -> ResilientTransport {
        ResilientTransport(base: base, link: quietSink, sleep: { log.add($0) })
    }

    func testReadRetriesThroughServerErrors() async throws {
        let base = ScriptedTransport([answer(503), answer(503), answer(200)])
        let log = DelayLog()
        let (_, status) = try await make(base, log).send(request("GET", path: "/rest/v1/things"))
        XCTAssertEqual(status, 200)
        XCTAssertEqual(base.seen.count, 3)
        XCTAssertEqual(log.all.count, 2)
        XCTAssertLessThanOrEqual(log.all[0], Backoff.read.ceiling(attempt: 0))
        XCTAssertLessThanOrEqual(log.all[1], Backoff.read.ceiling(attempt: 1))
    }

    func testKeyedWriteIsRepeatedWithTheSameRequest() async throws {
        let base = ScriptedTransport([.failure(URLError(.timedOut)), answer(200)])
        let log = DelayLog()
        let req = request("POST", path: "/rest/v1/rpc/send_thing", headers: ["X-Ledger-Key": "r-1", "X-Ledger-Class": "write"])
        let (_, status) = try await make(base, log).send(req)
        XCTAssertEqual(status, 200)
        XCTAssertEqual(base.seen.count, 2)
        XCTAssertEqual(base.seen[0], base.seen[1])
        XCTAssertEqual(base.seen[0].timeoutInterval, 12)
    }

    func testUnkeyedWriteIsNotRepeatedAfterItWasSent() async {
        let base = ScriptedTransport([.failure(URLError(.networkConnectionLost)), answer(200)])
        let log = DelayLog()
        do {
            _ = try await make(base, log).send(request("POST", path: "/rest/v1/rpc/send_thing"))
            XCTFail("expected a failure")
        } catch {
            XCTAssertEqual(error as? OnlineError, .offline)
        }
        XCTAssertEqual(base.seen.count, 1)
        XCTAssertTrue(log.all.isEmpty)
    }

    func testRetryAfterIsHonoured() async throws {
        let base = ScriptedTransport([answer(429, retryAfter: 3), answer(200)])
        let log = DelayLog()
        let (_, status) = try await make(base, log).send(request("GET", path: "/rest/v1/things"))
        XCTAssertEqual(status, 200)
        XCTAssertEqual(log.all, [3])
    }

    func testClientErrorIsReturnedAtOnce() async throws {
        let base = ScriptedTransport([answer(400), answer(200)])
        let log = DelayLog()
        let (_, status) = try await make(base, log).send(request("GET", path: "/rest/v1/things"))
        XCTAssertEqual(status, 400)
        XCTAssertEqual(base.seen.count, 1)
        XCTAssertTrue(log.all.isEmpty)
    }

    func testEveryAttemptTimingOutEndsInTimedOut() async {
        let timeouts: [Result<HTTPReply, Error>] = Array(repeating: .failure(URLError(.timedOut)), count: 5)
        let base = ScriptedTransport(timeouts)
        let log = DelayLog()
        let req = request("POST", path: "/rest/v1/rpc/send_thing", headers: ["X-Ledger-Key": "r-2"])
        do {
            _ = try await make(base, log).send(req)
            XCTFail("expected a failure")
        } catch {
            XCTAssertEqual(error as? OnlineError, .timedOut)
        }
        XCTAssertEqual(base.seen.count, 5)
    }

    func testPrivateHeadersAreNotSent() async throws {
        let base = ScriptedTransport([answer(200)])
        let req = request("POST", path: "/rest/v1/rpc/send_thing", headers: ["X-Ledger-Key": "r-3", "X-Ledger-Class": "read"])
        _ = try await make(base, DelayLog()).send(req)
        XCTAssertNil(base.seen[0].value(forHTTPHeaderField: "X-Ledger-Key"))
        XCTAssertNil(base.seen[0].value(forHTTPHeaderField: "X-Ledger-Class"))
        XCTAssertEqual(base.seen[0].timeoutInterval, 8)
    }
}
