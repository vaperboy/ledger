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

    func adminRemoveFakePlayers(reason: String) async throws {
        _ = try await rpcData("admin_remove_fake_players", ["p_reason": reason])
    }

    func adminAudit(before: Int?, limit: Int) async throws -> [AuditEntry] {
        var params: [String: Any] = ["p_limit": limit]
        if let before { params["p_before"] = before }
        return try decode([AuditEntry].self, try await rpcData("admin_audit_page", params))
    }

    // MARK: Admin app

    func adminConsole() async throws -> AdminConsole { try decode(AdminConsole.self, try await rpcData("admin_console")) }

    /// A purchase limit for a bundle or money pack; a nil cap removes it. The answer carries the store state.
    func adminSetLimit(kind: String, id: String, cap: Int?, period: String?) async throws -> Data {
        let c: Any = cap.map { (n: Int) -> Any in n } ?? NSNull()
        let p: Any = period.map { (t: String) -> Any in t } ?? NSNull()
        return try await rpcData("admin_set_limit", ["p_kind": kind, "p_id": id, "p_cap": c, "p_period": p])
    }

    /// A new gift code; the answer holds the plain code, shown once.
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

    /// Forces an event set on this account only; nil goes back to the rotation. The answer carries the store state.
    func adminForceEvent(_ set: String?) async throws -> Data {
        let v: Any = set.map { (t: String) -> Any in t } ?? NSNull()
        return try await rpcData("admin_force_event", ["p_set": v])
    }

    /// A test tool on this account (gold, unlock_all, reset_daily, reset_shelf, level). The answer carries the store state.
    func adminSelf(_ action: String, amount: Int?) async throws -> Data {
        let v: Any = amount.map { (n: Int) -> Any in n } ?? NSNull()
        return try await rpcData("admin_self", ["p_action": action, "p_amount": v])
    }
}

/// Everything the Admin app shows, from one server answer.
struct AdminConsole: Decodable, Sendable {
    var prices: [AdminPrice]
    var offers: [AdminOffer]
    var events: AdminEvents
    var gifts: [AdminGift]
    var audit: [AuditEntry]
}

/// One store price: the catalogue's and the one in force (an administrator's when overridden).
struct AdminPrice: Decodable, Sendable, Identifiable, Hashable {
    var kind: String
    var id: String
    var catalogue: Int?
    var current: Int?
    var overridden: Bool
    var key: String { kind + ":" + id }
}

/// A box bundle or money pack and its purchase limit, when it has one.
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
    /// When the rotation changes next, in seconds since 1970.
    var nextAt: Double
    /// The set forced on this account, or nil.
    var forced: String?
    var sets: [EventSetRow]

    func title(_ id: String?) -> String { sets.first { (s: EventSetRow) -> Bool in s.id == id }?.title ?? (id ?? "None") }
}

/// A gift code as the list shows it: never the code itself, only its last four characters when it was made here.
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
    /// The last day the code works, as yyyy-MM-dd (UTC), or nil.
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
