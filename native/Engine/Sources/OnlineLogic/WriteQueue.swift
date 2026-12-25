import Foundation

public enum JSONScalar: Codable, Equatable, Sendable {
    case string(String), number(Double), bool(Bool), object([String: JSONScalar]), array([JSONScalar]), null

    public init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null; return }
        if let b = try? c.decode(Bool.self) { self = .bool(b); return }
        if let n = try? c.decode(Double.self) { self = .number(n); return }
        if let s = try? c.decode(String.self) { self = .string(s); return }
        if let a = try? c.decode([JSONScalar].self) { self = .array(a); return }
        self = .object(try c.decode([String: JSONScalar].self))
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .string(let s): try c.encode(s)
        case .number(let n): try c.encode(n)
        case .bool(let b): try c.encode(b)
        case .object(let o): try c.encode(o)
        case .array(let a): try c.encode(a)
        case .null: try c.encodeNil()
        }
    }
}

public struct WriteIntent: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var op: String
    public var args: [String: JSONScalar]
    public var label: String
    public var scope: String
    public var createdAt: Double
    public var expiresAt: Double
    public var attempts: Int
    public var queueable: Bool
    public var notBefore: Double

    public init(id: String, op: String, args: [String: JSONScalar] = [:], label: String, scope: String, createdAt: Double, expiresAt: Double? = nil, attempts: Int = 0, queueable: Bool = true, notBefore: Double = 0) {
        self.id = id
        self.op = op
        self.args = args
        self.label = label
        self.scope = scope
        self.createdAt = createdAt
        self.expiresAt = expiresAt ?? createdAt + (WriteQueue.timeToLive[op] ?? 3600)
        self.attempts = attempts
        self.queueable = queueable
        self.notBefore = notBefore
    }
}

public enum QueueVerdict: Equatable, Sendable {
    case sent, retryLater(after: Double), rejected(serverKey: String), expired, dropped
}

public struct WriteQueue: Codable, Equatable, Sendable {
    public let capacity: Int
    public private(set) var items: [WriteIntent]

    public init(capacity: Int = 50) {
        self.capacity = capacity
        self.items = []
    }

    public static let maxAttempts = 8

    public static let timeToLive: [String: Double] = [
        "send_friend_request": 86_400,
        "accept_friend_request": 86_400,
        "decline_friend_request": 86_400,
        "cancel_friend_request": 86_400,
        "send_friend_message": 21_600,
        "send_friend_gift": 21_600,
        "market_cancel": 3_600,
        "claim_race_gold": 86_400,
        "claim_friend_goal": 86_400
    ]

    public mutating func enqueue(_ i: WriteIntent) -> Bool {
        guard items.count < capacity, !items.contains(where: { $0.id == i.id }) else { return false }
        items.append(i)
        return true
    }

    public func next(now: Double) -> WriteIntent? {
        var blocked = Set<String>()
        for item in items {
            if item.notBefore > now {
                blocked.insert(item.scope)
                continue
            }
            if blocked.contains(item.scope) { continue }
            return item
        }
        return nil
    }

    public mutating func settle(_ id: String, _ v: QueueVerdict, now: Double, random: Double) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        switch v {
        case .sent, .rejected, .expired, .dropped:
            items.remove(at: index)
        case .retryLater(let after):
            let attempt = items[index].attempts
            items[index].attempts += 1
            if items[index].attempts >= Self.maxAttempts {
                items.remove(at: index)
                return
            }
            let wait = max(after, Backoff.write.delay(attempt: attempt, random: random))
            items[index].notBefore = now + wait
        }
    }

    public mutating func prune(now: Double) -> [WriteIntent] {
        let gone = items.filter { $0.expiresAt <= now }
        items.removeAll { $0.expiresAt <= now }
        return gone
    }

    public func pending(scope: String) -> [WriteIntent] {
        items.filter { $0.scope == scope }
    }

    private enum CodingKeys: String, CodingKey { case capacity, items }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        capacity = try c.decode(Int.self, forKey: .capacity)
        items = try c.decode([WriteIntent].self, forKey: .items).filter(\.queueable)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(capacity, forKey: .capacity)
        try c.encode(items.filter(\.queueable), forKey: .items)
    }
}
