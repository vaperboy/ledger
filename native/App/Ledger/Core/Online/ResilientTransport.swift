import Foundation
import OnlineLogic

struct OnlineLinkSink: Sendable {
    var observe: @Sendable (LinkObservation) -> Void
    var sample: @Sendable (Double, Date, Date) -> Void

    static let live = OnlineLinkSink(
        observe: { (o: LinkObservation) in Task { @MainActor in OnlineLink.shared.observe(o) } },
        sample: { (now: Double, sent: Date, received: Date) in Task { @MainActor in OnlineLink.shared.sample(serverNow: now, sentAt: sent, receivedAt: received) } }
    )
}

struct ResilientTransport: HTTPTransport {
    let base: any HTTPTransport
    let link: OnlineLinkSink
    let sleep: @Sendable (Double) async -> Void

    init(base: any HTTPTransport = URLSession.shared, link: OnlineLinkSink = .live,
         sleep: @escaping @Sendable (Double) async -> Void = { try? await Task.sleep(nanoseconds: UInt64($0 * 1e9)) }) {
        self.base = base
        self.link = link
        self.sleep = sleep
    }

    func send(_ request: URLRequest) async throws -> (Data, Int) {
        let answer: HTTPReply = try await reply(request)
        return (answer.data, answer.status)
    }

    func reply(_ request: URLRequest) async throws -> HTTPReply {
        var req: URLRequest = request
        let keyed: Bool = req.value(forHTTPHeaderField: "X-Ledger-Key") != nil
        let method: String = (req.httpMethod ?? "GET").uppercased()
        let marked: Bool = req.value(forHTTPHeaderField: "X-Ledger-Class") == "read"
        let isRPC: Bool = req.url?.path.contains("/rest/v1/rpc/") == true
        let isRead: Bool = method == "GET" || method == "HEAD" || (method == "POST" && isRPC && marked)
        req.timeoutInterval = isRead ? 8 : 12
        req.setValue(nil, forHTTPHeaderField: "X-Ledger-Key")
        req.setValue(nil, forHTTPHeaderField: "X-Ledger-Class")
        let attempts: Int = RetryPolicy.attempts(keyed: keyed, isRead: isRead)
        let curve: Backoff = isRead ? .read : .write
        let began = Date()
        var lastAnswer: HTTPReply?
        var timeouts = 0
        var made = 0
        while made < attempts {
            let attempt: Int = made
            made += 1
            let sentAt = Date()
            var wait: Double?
            do {
                let answer: HTTPReply = try await base.reply(req)
                let seconds: Double = Date().timeIntervalSince(sentAt)
                if (200..<300).contains(answer.status) {
                    link.observe(.reply(seconds: seconds))
                    return answer
                }
                lastAnswer = answer
                switch RetryPolicy.classify(status: answer.status, urlErrorCode: nil, retryAfter: answer.retryAfter) {
                case .fail, .auth:
                    link.observe(.reply(seconds: seconds))
                    return answer
                case .retry:
                    wait = curve.delay(attempt: attempt, random: .random(in: 0...1))
                case .retryAfter(let seconds):
                    wait = seconds
                }
                link.observe(.failure(connect: false))
            } catch let error as URLError {
                let code: Int = error.errorCode
                let connect: Bool = [-1004, -1009, -1003, -1005].contains(code)
                let sent: Bool = ![-1004, -1009, -1003].contains(code)
                link.observe(.failure(connect: connect))
                lastAnswer = nil
                if code == -1001 { timeouts += 1 }
                guard RetryPolicy.classify(status: nil, urlErrorCode: code, retryAfter: nil) == .retry,
                      RetryPolicy.safeToRepeat(method: method, keyed: keyed, sent: sent) else {
                    throw code == -1001 ? OnlineError.timedOut : OnlineError.offline
                }
                wait = curve.delay(attempt: attempt, random: .random(in: 0...1))
            }
            guard made < attempts, let pause = wait else { break }
            if !isRead, Date().timeIntervalSince(began) + pause > 45 { break }
            await sleep(pause)
            try Task.checkCancellation()
        }
        if let answer = lastAnswer {
            if answer.status == 429 || answer.status == 503 { throw OnlineError.busy }
            return answer
        }
        throw timeouts == made ? OnlineError.timedOut : OnlineError.offline
    }
}
