import Foundation
import GameCore
import OnlineLogic

struct RunOnceResult: Decodable, Equatable, Sendable {
    var replayed: Bool?
    var raw: JSONValue

    init(replayed: Bool?, raw: JSONValue) {
        self.replayed = replayed
        self.raw = raw
    }

    init(from decoder: Decoder) throws {
        let value: JSONValue = try JSONValue(from: decoder)
        var flag: Bool?
        if case .object(let o) = value, case .bool(let b)? = o["replayed"] { flag = b }
        self.init(replayed: flag, raw: value)
    }
}

struct DeviceClaim: Decodable, Equatable, Sendable {
    var holder: String
    var epoch: Int
    var idleSeconds: Double?
    var now: Double?

    enum CodingKeys: String, CodingKey {
        case holder, epoch, now
        case idleSeconds = "idle_seconds"
    }
}

struct LiveEventRow: Decodable, Equatable, Sendable {
    var id: Int
    var topic: String
    var kind: String
    var ref: String
}

struct LiveBatch: Decodable, Equatable, Sendable {
    var cursor: Int
    var events: [LiveEventRow]
    var reset: Bool
    var now: Double?

    init(cursor: Int, events: [LiveEventRow], reset: Bool, now: Double?) {
        self.cursor = cursor
        self.events = events
        self.reset = reset
        self.now = now
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        cursor = try c.decode(Int.self, forKey: .cursor)
        events = (try? c.decode([LiveEventRow].self, forKey: .events)) ?? []
        reset = (try? c.decode(Bool.self, forKey: .reset)) ?? false
        now = try? c.decode(Double.self, forKey: .now)
    }

    enum CodingKeys: String, CodingKey { case cursor, events, reset, now }
}

struct SaveReceipt: Decodable, Equatable, Sendable {
    var rev: Int
}

struct RequestStatus: Decodable, Equatable, Sendable {
    var done: Bool
    var result: JSONValue?
}

protocol OnlineWriteService: Sendable {
    func runOnce(key: String, op: String, args: [String: JSONScalar], device: String) async throws -> RunOnceResult
    func requestStatus(key: String) async throws -> RequestStatus
    func claimDevice(_ device: String, takeover: Bool) async throws -> DeviceClaim
    func reserveSettlements(device: String) async throws -> [OnlineSettlementRow]
    func saveGame(slot: Int, payload: String, expect: Int?, force: Bool, device: String) async throws -> SaveReceipt
    func saveRevision(slot: Int) async throws -> Int
    func resetSaveSlot(slot: Int, device: String) async throws
}

extension OnlineWriteService {
    func resetSaveSlot(slot: Int, device: String) async throws {}
}

extension SupabaseOnlineService {
    func runOnce(key: String, op: String, args: [String: JSONScalar], device: String) async throws -> RunOnceResult {
        let body: [String: Any] = args.mapValues { (s: JSONScalar) -> Any in s.wire }
        let data: Data = try await rpcData("run_once", ["p_request": key, "p_op": op, "p_args": body, "p_device": device], key: key)
        return try decode(RunOnceResult.self, data)
    }

    func requestStatus(key: String) async throws -> RequestStatus {
        try decode(RequestStatus.self, try await rpcData("request_status", ["p_request": key], read: true))
    }

    func claimDevice(_ device: String, takeover: Bool) async throws -> DeviceClaim {
        let sent: Double = Date().timeIntervalSince1970
        let claim: DeviceClaim = try decode(DeviceClaim.self, try await rpcData("claim_device", ["p_device": device, "p_takeover": takeover]))
        await feedSkew(claim.now, sentAt: sent)
        return claim
    }

    func friendsPresence() async throws -> JSONValue { try decode(JSONValue.self, try await rpcData("friends_presence")) }

    func sendChat(thread: String, kind: String, body: String, data: [String: Any], key: String) async throws -> JSONValue {
        try decode(JSONValue.self, try await rpcData("send_chat", ["p_thread": thread, "p_kind": kind, "p_body": body, "p_data": data, "p_request": key]))
    }

    func chatSince(thread: String, after: Int?) async throws -> JSONValue {
        var params: [String: Any] = ["p_thread": thread]
        params["p_after"] = after.map { (n: Int) -> Any in n } ?? NSNull()
        return try decode(JSONValue.self, try await rpcData("chat_since", params))
    }

    func chatRead(thread: String, upTo: Int) async throws {
        _ = try await rpcData("chat_read", ["p_thread": thread, "p_upto": upTo])
    }

    func chatUnread() async throws -> JSONValue { try decode(JSONValue.self, try await rpcData("chat_unread")) }

    func saveGame(slot: Int, payload: String, expect: Int?, force: Bool, device: String) async throws -> SaveReceipt {
        var params: [String: Any] = ["p_slot": slot, "p_payload": payload, "p_force": force, "p_device": device]
        params["p_expect"] = expect.map { (n: Int) -> Any in n } ?? NSNull()
        return try decode(SaveReceipt.self, try await rpcData("save_game", params))
    }

    func resetSaveSlot(slot: Int, device: String) async throws {
        _ = try await rpcData("reset_save_slot", ["p_slot": slot, "p_device": device])
    }

    func saveRevision(slot: Int) async throws -> Int {
        try decode(Int.self, try await rpcData("save_rev", ["p_slot": slot], read: true))
    }

    func reserveSettlements(device: String) async throws -> [OnlineSettlementRow] {
        try decode([OnlineSettlementRow].self, try await rpcData("reserve_settlements", ["p_device": device]))
    }

    private func feedSkew(_ serverNow: Double?, sentAt: Double) async {
        guard let serverNow else { return }
        await OnlineLink.shared.sample(serverNow: serverNow, sentAt: Date(timeIntervalSince1970: sentAt), receivedAt: Date())
    }
}

extension MockOnlineService {
    func runOnce(key: String, op: String, args: [String: JSONScalar], device: String) async throws -> RunOnceResult {
        RunOnceResult(replayed: false, raw: .object([:]))
    }

    func requestStatus(key: String) async throws -> RequestStatus { RequestStatus(done: true, result: nil) }

    func claimDevice(_ device: String, takeover: Bool) async throws -> DeviceClaim {
        DeviceClaim(holder: device, epoch: 0, idleSeconds: 0, now: nil)
    }

    func reserveSettlements(device: String) async throws -> [OnlineSettlementRow] { try await pendingSettlements() }

    func saveGame(slot: Int, payload: String, expect: Int?, force: Bool, device: String) async throws -> SaveReceipt {
        try await saveAccountGame(payload)
        return SaveReceipt(rev: (expect ?? 0) + 1)
    }

    func saveRevision(slot: Int) async throws -> Int { 0 }
}

extension JSONScalar {
    var wire: Any {
        switch self {
        case .string(let s): return s
        case .number(let n): return n
        case .bool(let b): return b
        case .object(let o): return o.mapValues { (v: JSONScalar) -> Any in v.wire }
        case .array(let a): return a.map { (v: JSONScalar) -> Any in v.wire }
        case .null: return NSNull()
        }
    }

    init(_ value: JSONValue) {
        switch value {
        case .null: self = .null
        case .bool(let b): self = .bool(b)
        case .number(let n): self = .number(n)
        case .string(let s): self = .string(s)
        case .array(let a): self = .array(a.map { (v: JSONValue) -> JSONScalar in JSONScalar(v) })
        case .object(let o): self = .object(o.mapValues { (v: JSONValue) -> JSONScalar in JSONScalar(v) })
        }
    }
}
