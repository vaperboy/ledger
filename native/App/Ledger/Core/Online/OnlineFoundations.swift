import Foundation
import Observation

enum RequestKey {
    static func make() -> String { "r-" + UUID().uuidString.lowercased() }
}

struct Backoff: Sendable {
    var base: Double
    var cap: Double
    var factor: Double = 2

    func ceiling(attempt: Int) -> Double { min(cap, base * pow(factor, Double(attempt))) }
    func delay(attempt: Int, random: Double) -> Double { ceiling(attempt: attempt) * random }

    static let read = Backoff(base: 0.5, cap: 4)
    static let write = Backoff(base: 1, cap: 15)
    static let probe = Backoff(base: 1, cap: 30)
}

enum JSONScalar: Codable, Equatable, Sendable {
    case string(String), number(Double), bool(Bool)

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let b = try? c.decode(Bool.self) { self = .bool(b) }
        else if let n = try? c.decode(Double.self) { self = .number(n) }
        else { self = .string(try c.decode(String.self)) }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .string(let s): try c.encode(s)
        case .number(let n): try c.encode(n)
        case .bool(let b): try c.encode(b)
        }
    }

    var any: Any {
        switch self {
        case .string(let s): return s
        case .number(let n): return n
        case .bool(let b): return b
        }
    }
}

struct WriteIntent: Codable, Equatable, Identifiable, Sendable {
    var id: String
    var op: String
    var args: [String: JSONScalar]
    var label: String
    var scope: String
    var createdAt: Double
    var expiresAt: Double
    var attempts: Int = 0
    var queueable: Bool = true
    var notBefore: Double = 0
}

enum QueueVerdict: Equatable, Sendable {
    case sent, retryLater(after: Double), rejected(serverKey: String), expired, dropped
}

struct WriteQueue: Codable, Equatable, Sendable {
    private(set) var items: [WriteIntent] = []
    var capacity: Int = 50

    init(capacity: Int = 50) { self.capacity = capacity }

    static let timeToLive: [String: Double] = [
        "send_friend_request": 86_400, "accept_friend_request": 86_400, "decline_friend_request": 86_400,
        "cancel_friend_request": 86_400, "send_friend_message": 21_600, "send_friend_gift": 21_600,
        "market_cancel": 3_600, "claim_race_gold": 86_400, "claim_friend_goal": 86_400
    ]

    mutating func enqueue(_ i: WriteIntent) -> Bool {
        guard items.count < capacity, !items.contains(where: { $0.id == i.id }) else { return false }
        items.append(i)
        return true
    }

    func next(now: Double) -> WriteIntent? {
        var blocked: Set<String> = []
        for i in items {
            if i.notBefore > now { blocked.insert(i.scope); continue }
            if blocked.contains(i.scope) { continue }
            return i
        }
        return nil
    }

    mutating func settle(_ id: String, _ v: QueueVerdict, now: Double, random: Double) {
        guard let at = items.firstIndex(where: { $0.id == id }) else { return }
        switch v {
        case .sent, .rejected, .expired, .dropped:
            items.remove(at: at)
        case .retryLater(let after):
            items[at].attempts += 1
            if items[at].attempts >= 8 { items.remove(at: at); return }
            items[at].notBefore = now + max(after, Backoff.write.delay(attempt: items[at].attempts - 1, random: random))
        }
    }

    mutating func prune(now: Double) -> [WriteIntent] {
        let gone: [WriteIntent] = items.filter { $0.expiresAt <= now }
        items.removeAll { $0.expiresAt <= now }
        return gone
    }

    func pending(scope: String) -> [WriteIntent] { items.filter { $0.scope == scope } }

    var queueableOnly: WriteQueue {
        var q = WriteQueue(capacity: capacity)
        q.items = items.filter { $0.queueable }
        return q
    }
}

struct Overlay: Equatable, Identifiable, Sendable {
    enum Kind: Equatable, Sendable { case figure(delta: Double), mark(String), insert, remove, hold(Double) }
    var id: String
    var scope: String
    var kind: Kind
    var startedAt: Double
}

struct RollbackNote: Equatable, Sendable {
    var scope: String
    var reason: String
    var id: String
}

struct OverlayLedger: Equatable, Sendable {
    private(set) var all: [Overlay] = []

    mutating func begin(_ o: Overlay) {
        guard !all.contains(where: { $0.id == o.id }) else { return }
        all.append(o)
    }

    mutating func confirm(_ id: String) { all.removeAll { $0.id == id } }

    mutating func rollBack(_ id: String, reason: String) -> RollbackNote? {
        guard let o = all.first(where: { $0.id == id }) else { return nil }
        all.removeAll { $0.id == id }
        return RollbackNote(scope: o.scope, reason: reason, id: id)
    }

    func overlays(scope: String) -> [Overlay] { all.filter { $0.scope == scope } }

    func figureDelta(scope: String) -> Double {
        overlays(scope: scope).reduce(0) { (sum: Double, o: Overlay) -> Double in
            if case .figure(let d) = o.kind { return sum + d }
            return sum
        }
    }

    func isPending(scope: String) -> Bool { all.contains { $0.scope == scope } }

    mutating func stale(now: Double, olderThan: Double) -> [Overlay] {
        let old: [Overlay] = all.filter { now - $0.startedAt > olderThan }
        all.removeAll { now - $0.startedAt > olderThan }
        return old
    }
}

enum ConflictContext: Equatable, Sendable {
    case none, auction(endedSoldToOther: Bool), deal, startupOffer, friend, vote, message, queued
}

enum VoiceTone: String, Sendable { case good, warn, bad, info }

struct Voice: Equatable, Sendable {
    var text: String
    var rollBack: Bool
    var refetch: Bool
    var retry: Bool
    var tone: VoiceTone
}

enum ConflictVoice {
    enum TransportKind: Sendable { case offline, timedOut, busy, unknownOutcome, signedOut }

    static func voice(serverKey: String, amount: String, context: ConflictContext) -> Voice {
        func v(_ text: String, roll: Bool = true, refetch: Bool = false, retry: Bool = false, tone: VoiceTone = .warn) -> Voice {
            Voice(text: text, rollBack: roll, refetch: refetch, retry: retry, tone: tone)
        }
        switch serverKey {
        case "not_live":
            if case .auction(true) = context { return v("Someone bought it a moment before you. You were not charged.", refetch: true) }
            return v("This auction ended before your bid arrived. You were not charged.", refetch: true)
        case "auction_low", "too_low": return v("Someone bid first. The lowest bid is now \(amount).", refetch: true)
        case "auction_cash": return v("Not enough cash, counting what is held in your bids.")
        case "already_leading": return v("You already lead this auction.", roll: false, tone: .info)
        case "not_found", "listing_closed": return v("The seller took it off the market. Your money is back.", refetch: true)
        case "offer_expired":
            if context == .startupOffer { return v("Someone took this stake a moment before you.", refetch: true) }
            return v("That offer is no longer open.", refetch: true)
        case "changed_meanwhile": return v("This changed while you were looking. Check it and try again.", roll: false, refetch: true)
        case "gone": return v("This is no longer available.", refetch: true)
        case "not_enough_gold": return v("You need \(amount) more gold.")
        case "other_device": return v("Ledger is open on another phone. Use this one here to continue.", retry: true)
        case "save_conflict": return v("Another phone saved this game more recently.", roll: false)
        case "rate_limited": return v("Too many requests. Wait a moment and try again.", retry: true)
        case "deal_open", "already_friends", "request_pending", "already_set": return v(serverKey, roll: false, tone: .info)
        default: return v(serverKey, tone: .bad)
        }
    }

    static func transport(_ kind: TransportKind) -> Voice {
        switch kind {
        case .offline: return Voice(text: "You are offline. Try again when you are back online.", rollBack: true, refetch: false, retry: true, tone: .warn)
        case .timedOut: return Voice(text: "The server took too long. Check your connection and try again.", rollBack: true, refetch: false, retry: true, tone: .warn)
        case .busy: return Voice(text: "The server is busy. Try again in a moment.", rollBack: true, refetch: false, retry: true, tone: .warn)
        case .unknownOutcome: return Voice(text: "Not confirmed. Check your orders before trying again.", rollBack: true, refetch: true, retry: false, tone: .warn)
        case .signedOut: return Voice(text: "Sign in to use this.", rollBack: true, refetch: false, retry: false, tone: .warn)
        }
    }
}

enum LinkQuality: String, Codable, Sendable { case online, slow, offline, reconnecting }

@MainActor @Observable
final class OnlineLink {
    static let shared = OnlineLink()

    var quality: LinkQuality = .online
    var queueCount = 0
    private(set) var offset: Double = 0

    var canWrite: Bool { quality != .offline }

    var serverNow: Date { Date().addingTimeInterval(offset) }

    func sample(serverNow: Double, sentAt: Double, receivedAt: Double) {
        guard receivedAt - sentAt <= 5 else { return }
        offset = serverNow - (sentAt + receivedAt) / 2
    }
}
