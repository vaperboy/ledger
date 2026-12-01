import Foundation

public enum JSONTree: Codable, Equatable, Sendable {
    case object([String: JSONTree])
    case array([JSONTree])
    case string(String)
    case number(Double)
    case bool(Bool)
    case null

    public init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null; return }
        if let b = try? c.decode(Bool.self) { self = .bool(b); return }
        if let n = try? c.decode(Double.self) { self = .number(n); return }
        if let s = try? c.decode(String.self) { self = .string(s); return }
        if let a = try? c.decode([JSONTree].self) { self = .array(a); return }
        self = .object(try c.decode([String: JSONTree].self))
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .object(let o): try c.encode(o)
        case .array(let a): try c.encode(a)
        case .string(let s): try c.encode(s)
        case .number(let n): try c.encode(n)
        case .bool(let b): try c.encode(b)
        case .null: try c.encodeNil()
        }
    }

    public subscript(key: String) -> JSONTree? {
        if case .object(let o) = self { return o[key] }
        return nil
    }

    public var stringValue: String? {
        if case .string(let s) = self { return s }
        return nil
    }

    public var numberValue: Double? {
        if case .number(let n) = self { return n }
        return nil
    }
}

public struct PhoenixFrame: Codable, Equatable, Sendable {
    public var topic: String
    public var event: String
    public var payload: JSONTree
    public var ref: String?
    public var joinRef: String?

    public init(topic: String, event: String, payload: JSONTree, ref: String? = nil, joinRef: String? = nil) {
        self.topic = topic
        self.event = event
        self.payload = payload
        self.ref = ref
        self.joinRef = joinRef
    }

    private enum CodingKeys: String, CodingKey {
        case topic, event, payload, ref
        case joinRef = "join_ref"
    }
}

public struct LiveRow: Equatable, Sendable {
    public var id: Int
    public var topic: String
    public var kind: String
    public var ref: String

    public init(id: Int, topic: String, kind: String, ref: String) {
        self.id = id
        self.topic = topic
        self.kind = kind
        self.ref = ref
    }
}

public enum RealtimeFrames {
    public enum Incoming: Equatable {
        case ok(String?)
        case error(String?, String)
        case change(LiveRow)
        case typing(from: String)
        case closed
        case other
    }

    public static func join(topic: String, filterTopics: [String], accessToken: String, ref: Int) -> PhoenixFrame {
        let change: JSONTree = .object([
            "event": .string("INSERT"),
            "schema": .string("public"),
            "table": .string("live_feed"),
            "filter": .string("topic=in.(\(filterTopics.joined(separator: ",")))")
        ])
        let config: JSONTree = .object([
            "postgres_changes": .array([change]),
            "broadcast": .object(["self": .bool(false)]),
            "private": .bool(false)
        ])
        return PhoenixFrame(
            topic: topic,
            event: "phx_join",
            payload: .object(["config": config, "access_token": .string(accessToken)]),
            ref: String(ref),
            joinRef: String(ref)
        )
    }

    public static func joinPair(topic: String, accessToken: String, ref: Int) -> PhoenixFrame {
        let config: JSONTree = .object([
            "broadcast": .object(["self": .bool(false)]),
            "private": .bool(true)
        ])
        return PhoenixFrame(
            topic: topic,
            event: "phx_join",
            payload: .object(["config": config, "access_token": .string(accessToken)]),
            ref: String(ref),
            joinRef: String(ref)
        )
    }

    public static func heartbeat(ref: Int) -> PhoenixFrame {
        PhoenixFrame(topic: "phoenix", event: "heartbeat", payload: .object([:]), ref: String(ref))
    }

    public static func accessToken(topic: String, token: String, ref: Int) -> PhoenixFrame {
        PhoenixFrame(topic: topic, event: "access_token", payload: .object(["access_token": .string(token)]), ref: String(ref))
    }

    public static func leave(topic: String, ref: Int) -> PhoenixFrame {
        PhoenixFrame(topic: topic, event: "phx_leave", payload: .object([:]), ref: String(ref))
    }

    public static func typing(topic: String, from: String, ref: Int) -> PhoenixFrame {
        let inner: JSONTree = .object(["from": .string(from)])
        let payload: JSONTree = .object([
            "type": .string("broadcast"),
            "event": .string("typing"),
            "payload": inner
        ])
        return PhoenixFrame(topic: topic, event: "broadcast", payload: payload, ref: String(ref))
    }

    public static func decode(_ data: Data) -> Incoming {
        guard let frame = try? JSONDecoder().decode(PhoenixFrame.self, from: data) else { return .other }
        switch frame.event {
        case "phx_reply":
            let status = frame.payload["status"]?.stringValue
            if status == "ok" { return .ok(frame.ref) }
            let reason = frame.payload["response"]?["reason"]?.stringValue ?? status ?? ""
            return .error(frame.ref, reason)
        case "postgres_changes":
            guard let record = frame.payload["data"]?["record"],
                  let id = record["id"]?.numberValue,
                  let topic = record["topic"]?.stringValue,
                  let kind = record["kind"]?.stringValue else { return .other }
            return .change(LiveRow(id: Int(id), topic: topic, kind: kind, ref: record["ref"]?.stringValue ?? ""))
        case "broadcast":
            if frame.payload["event"]?.stringValue == "typing",
               let from = frame.payload["payload"]?["from"]?.stringValue {
                return .typing(from: from)
            }
            return .other
        case "phx_close", "phx_error":
            return .closed
        default:
            return .other
        }
    }
}
