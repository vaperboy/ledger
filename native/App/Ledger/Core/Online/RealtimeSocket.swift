import Foundation
import OnlineLogic

enum RealtimeEvent: Equatable, Sendable {
    case joined
    case row(LiveRow)
    case typing(thread: String, from: String)
    case closed
}

@MainActor
protocol LiveSocketing: AnyObject {
    var events: AsyncStream<RealtimeEvent> { get }
    func connect(token: String)
    func join(topics: [LiveTopic])
    func joinThread(_ key: String)
    func leaveThread(_ key: String)
    func sendTyping(thread: String, from: String)
    func updateToken(_ token: String)
    func close()
}

@MainActor
final class RealtimeSocket: LiveSocketing {
    let events: AsyncStream<RealtimeEvent>
    private let continuation: AsyncStream<RealtimeEvent>.Continuation
    private let session: URLSession
    private var task: URLSessionWebSocketTask?
    private var receiver: Task<Void, Never>?
    private var beat: Task<Void, Never>?
    private var token = ""
    private var nextRef = 0
    private var liveJoinRef: String?
    private var liveJoined = false
    private var finished = false

    private static let liveChannel = "realtime:live"
    private static let threadPrefix = "realtime:thread:"
    private static let heartbeatSeconds: UInt64 = 25

    init(session: URLSession = .shared) {
        let pair = AsyncStream<RealtimeEvent>.makeStream()
        events = pair.stream
        continuation = pair.continuation
        self.session = session
    }

    func connect(token: String) {
        guard task == nil, !finished, let base = OnlineConfig.projectURL,
              var parts = URLComponents(url: base, resolvingAgainstBaseURL: false) else {
            fail()
            return
        }
        parts.scheme = "wss"
        parts.path = "/realtime/v1/websocket"
        parts.queryItems = [
            URLQueryItem(name: "apikey", value: OnlineConfig.publishableKey),
            URLQueryItem(name: "vsn", value: "1.0.0")
        ]
        guard let url = parts.url else {
            fail()
            return
        }
        self.token = token
        let socket = session.webSocketTask(with: url)
        task = socket
        socket.resume()
        receiver = Task { [weak self] in
            while !Task.isCancelled {
                do {
                    let message = try await socket.receive()
                    guard let self else { return }
                    switch message {
                    case .string(let text): self.handle(Data(text.utf8))
                    case .data(let data): self.handle(data)
                    @unknown default: break
                    }
                } catch {
                    self?.fail()
                    return
                }
            }
        }
        beat = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: Self.heartbeatSeconds * 1_000_000_000)
                guard !Task.isCancelled, let self else { return }
                self.send(RealtimeFrames.heartbeat(ref: self.makeRef()))
            }
        }
    }

    func join(topics: [LiveTopic]) {
        guard task != nil, !finished else { return }
        if liveJoined || liveJoinRef != nil {
            send(RealtimeFrames.leave(topic: Self.liveChannel, ref: makeRef()))
        }
        liveJoined = false
        let frame = RealtimeFrames.join(topic: Self.liveChannel, filterTopics: topics.map(\.wire), accessToken: token, ref: makeRef())
        liveJoinRef = frame.ref
        send(frame)
    }

    func joinThread(_ key: String) {
        guard task != nil, !finished else { return }
        send(RealtimeFrames.joinPair(topic: Self.threadPrefix + key, accessToken: token, ref: makeRef()))
    }

    func leaveThread(_ key: String) {
        guard task != nil, !finished else { return }
        send(RealtimeFrames.leave(topic: Self.threadPrefix + key, ref: makeRef()))
    }

    func sendTyping(thread: String, from: String) {
        guard task != nil, !finished else { return }
        send(RealtimeFrames.typing(topic: Self.threadPrefix + thread, from: from, ref: makeRef()))
    }

    func updateToken(_ token: String) {
        self.token = token
        guard task != nil, !finished else { return }
        send(RealtimeFrames.accessToken(topic: Self.liveChannel, token: token, ref: makeRef()))
    }

    func close() {
        guard !finished else { return }
        finished = true
        receiver?.cancel()
        beat?.cancel()
        task?.cancel(with: .goingAway, reason: nil)
        task = nil
        continuation.finish()
    }

    private func fail() {
        guard !finished else { return }
        continuation.yield(.closed)
        close()
    }

    private func makeRef() -> Int {
        nextRef += 1
        return nextRef
    }

    private func send(_ frame: PhoenixFrame) {
        guard let task, let data = try? JSONEncoder().encode(frame) else { return }
        task.send(.string(String(decoding: data, as: UTF8.self))) { [weak self] error in
            guard error != nil else { return }
            Task { @MainActor in self?.fail() }
        }
    }

    private func handle(_ data: Data) {
        switch RealtimeFrames.decode(data) {
        case .ok(let ref):
            guard !liveJoined, let liveJoinRef, ref == liveJoinRef else { return }
            liveJoined = true
            continuation.yield(.joined)
        case .error(let ref, _):
            if ref == liveJoinRef { fail() }
        case .change(let row):
            continuation.yield(.row(row))
        case .typing(let from):
            guard let thread = Self.thread(in: data) else { return }
            continuation.yield(.typing(thread: thread, from: from))
        case .closed:
            fail()
        case .other:
            break
        }
    }

    private static func thread(in data: Data) -> String? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let topic = object["topic"] as? String, topic.hasPrefix(threadPrefix) else { return nil }
        return String(topic.dropFirst(threadPrefix.count))
    }
}
