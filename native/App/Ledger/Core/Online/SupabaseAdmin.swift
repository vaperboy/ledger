import Foundation

extension SupabaseOnlineService {
    func redeemAdminCode(_ code: String) async throws -> AdminCodeResult {
        struct Answer: Decodable { var ok: Bool; var reason: String }
        let a: Answer = try decode(Answer.self, try await rpcData("redeem_code", ["p_code": code]))
        switch a.reason {
        case "granted": return .granted
        case "already_admin": return .alreadyAdmin
        case "locked": return .locked
        default: return a.ok ? .granted : .invalid
        }
    }

    func adminSnapshot() async throws -> AdminSnapshot { try decode(AdminSnapshot.self, try await rpcData("admin_overview")) }

    func adminSetRule(key: String, value: Double, reason: String) async throws {
        _ = try await rpcData("admin_set_rule", ["p_key": key, "p_value": value, "p_reason": reason])
    }

    func adminDecide(id: String, approve: Bool, reason: String) async throws {
        _ = try await rpcData("admin_decide", ["p_id": id, "p_approve": approve, "p_reason": reason])
    }

    func adminAudit(before: Int?, limit: Int) async throws -> [AuditEntry] {
        var params: [String: Any] = ["p_limit": limit]
        if let before { params["p_before"] = before }
        return try decode([AuditEntry].self, try await rpcData("admin_audit_page", params))
    }

    func adminConsole() async throws -> AdminConsole { try decode(AdminConsole.self, try await rpcData("admin_console")) }

    func adminSetLimit(kind: String, id: String, cap: Int?, period: String?) async throws -> Data {
        let c: Any = cap.map { (n: Int) -> Any in n } ?? NSNull()
        let p: Any = period.map { (t: String) -> Any in t } ?? NSNull()
        return try await rpcData("admin_set_limit", ["p_kind": kind, "p_id": id, "p_cap": c, "p_period": p])
    }

    func adminCreateGift(_ gift: AdminGiftDraft) async throws -> AdminNewGift {
        let expiry: Any = gift.expiry.map { (d: String) -> Any in d } ?? NSNull()
        return try decode(AdminNewGift.self, try await rpcData("admin_create_gift", [
            "p_gold": gift.gold, "p_items": gift.items, "p_boxes": gift.boxes, "p_uses": gift.uses, "p_expiry": expiry, "p_note": gift.note]))
    }

    func adminFindPlayers(_ query: String) async throws -> [AdminPlayer] {
        try decode([AdminPlayer].self, try await rpcData("admin_find_players", ["p_query": query]))
    }

    func adminGrant(player: String, gold: Int, item: String?, box: String?, boxes: Int, reason: String) async throws {
        let i: Any = item.map { (t: String) -> Any in t } ?? NSNull()
        let b: Any = box.map { (t: String) -> Any in t } ?? NSNull()
        _ = try await rpcData("admin_grant", ["p_player": player, "p_gold": gold, "p_item": i, "p_box": b, "p_box_count": boxes, "p_reason": reason])
    }

    func adminForceEvent(_ set: String?) async throws -> Data {
        let v: Any = set.map { (t: String) -> Any in t } ?? NSNull()
        return try await rpcData("admin_force_event", ["p_set": v])
    }

    func adminBots() async throws -> AdminBots { try decode(AdminBots.self, try await rpcData("admin_bots")) }

    func adminBotsPause(_ paused: Bool) async throws {
        _ = try await rpcData("admin_bots_pause", ["p_paused": paused])
    }

    func adminBotsCount(_ count: Int?) async throws {
        let v: Any = count.map { (n: Int) -> Any in n } ?? NSNull()
        _ = try await rpcData("admin_bots_count", ["p_count": v])
    }

    func adminSelf(_ action: String, amount: Int?) async throws -> Data {
        let v: Any = amount.map { (n: Int) -> Any in n } ?? NSNull()
        return try await rpcData("admin_self", ["p_action": action, "p_amount": v])
    }
}

struct AdminConsole: Decodable, Sendable {
    var prices: [AdminPrice]
    var offers: [AdminOffer]
    var events: AdminEvents
    var gifts: [AdminGift]
    var audit: [AuditEntry]
}

struct AdminPrice: Decodable, Sendable, Identifiable, Hashable {
    var kind: String
    var id: String
    var catalogue: Int?
    var current: Int?
    var overridden: Bool
    var key: String { kind + ":" + id }
}

struct AdminOffer: Decodable, Sendable, Identifiable, Hashable {
    var kind: String
    var id: String
    var price: Int
    var cap: Int?
    var period: String?
    var featured: Bool
    var key: String { kind + ":" + id }
}

struct AdminEvents: Decodable, Sendable {
    struct EventSetRow: Decodable, Sendable, Hashable { var id: String; var title: String }
    var current: String?
    var next: String?
    var nextAt: Double
    var forced: String?
    var sets: [EventSetRow]

    func title(_ id: String?) -> String { sets.first { (s: EventSetRow) -> Bool in s.id == id }?.title ?? (id ?? "None") }
}

struct AdminGift: Decodable, Sendable, Identifiable, Hashable {
    var id: String
    var note: String
    var hint: String?
    var gold: Int
    var items: [String]
    var boxes: [String: Int]
    var uses: Int
    var used: Int
    var redeemed: Int
    var expiresAt: Double?
    var expired: Bool
    var createdAt: Double
    var by: String
}

struct AdminGiftDraft: Sendable {
    var gold: Int
    var items: [String]
    var boxes: [String: Int]
    var uses: Int
    var expiry: String?
    var note: String
}

struct AdminNewGift: Decodable, Sendable {
    var code: String
    var gifts: [AdminGift]
}

struct AdminPlayer: Decodable, Sendable, Identifiable, Hashable {
    var id: String
    var code: String
    var name: String
    var username: String?
}

struct AdminBots: Decodable, Sendable {
    var paused: Bool
    var count: Int?
    var automatic: Int
    var active: Int
    var companies: [AdminBotCompany]

    var target: Int { count ?? automatic }
}

struct AdminBotCompany: Decodable, Sendable, Identifiable, Hashable {
    var id: String
    var name: String
    var trade: String
    var city: String
    var country: String
    var currency: String
    var cash: Double
    var status: String
    var staff: Int
    var health: String
    var actions: [AdminBotAction]

    var healthTitle: String { OnlineCompanyHealth(rawValue: health)?.title ?? health.capitalized }
}

struct AdminBotAction: Decodable, Sendable, Hashable {
    var at: Double
    var kind: String
    var amount: Double?
}
