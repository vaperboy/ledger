import Foundation

extension SupabaseOnlineService {
    func adminToday() async throws -> AdminToday { try decode(AdminToday.self, try await rpcData("admin_today", read: true)) }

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

    func adminLaunchConfig() async throws -> LaunchConfig { try decode(LaunchConfig.self, try await rpcData("admin_launch_config", read: true)) }

    func adminSetLaunchConfig(_ config: LaunchConfig) async throws {
        _ = try await rpcData("admin_set_launch_config", [
            "p_min_build": config.minBuild, "p_maintenance": config.maintenance, "p_message": config.message, "p_store_url": config.storeUrl,
        ])
    }

    func adminCrashes() async throws -> [CrashBuild] { try decode([CrashBuild].self, try await rpcData("admin_crash_list", ["p_limit": 20], read: true)) }

    func adminUsageReport() async throws -> AdminUsageReport {
        AdminUsageReport(usage: try decode(AdminUsage.self, try await rpcData("admin_usage", ["p_weeks": 8])),
                         retention: try decode(AdminRetention.self, try await rpcData("admin_analytics_retention", ["p_days": 60], read: true)),
                         funnel: try decode(AdminFunnel.self, try await rpcData("admin_analytics_funnel", ["p_days": 30], read: true)))
    }

    func adminHealth() async throws -> AdminHealth { try decode(AdminHealth.self, try await rpcData("admin_health", ["p_days": 30], read: true)) }

    func adminActivity() async throws -> AdminActivity { try decode(AdminActivity.self, try await rpcData("admin_activity", ["p_days": 30], read: true)) }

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

    func adminReports(open: Bool) async throws -> AdminReports { try decode(AdminReports.self, try await rpcData("admin_reports", ["p_open": open])) }

    func adminGrowthCeiling() async throws -> AdminCeilingList { try decode(AdminCeilingList.self, try await rpcData("admin_growth_ceiling", read: true)) }

    func adminReportAct(_ report: String, action: String, kind: String?, ref: String?) async throws {
        let k: Any = kind.map { (t: String) -> Any in t } ?? NSNull()
        let r: Any = ref.map { (t: String) -> Any in t } ?? NSNull()
        _ = try await rpcData("admin_report_act", ["p_report": report, "p_action": action, "p_kind": k, "p_ref": r])
    }

    func adminComputerPlayers() async throws -> AdminComputerPlayers { try decode(AdminComputerPlayers.self, try await rpcData("admin_computer_players")) }

    func adminComputerPlayerListings(_ id: String) async throws -> [AdminComputerListing] {
        try decode([AdminComputerListing].self, try await rpcData("admin_computer_player_listings", ["p_user": id]))
    }

    func adminComputerPlayerPause(_ id: String, paused: Bool, reason: String) async throws {
        _ = try await rpcData("admin_computer_player_pause", ["p_user": id, "p_paused": paused, "p_reason": reason])
    }

    func adminComputerPlayersPauseAll(paused: Bool, reason: String) async throws {
        _ = try await rpcData("admin_computer_players_pause_all", ["p_paused": paused, "p_reason": reason])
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
    var gifts: [AdminGift]?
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

struct AdminComputerPlayers: Decodable, Sendable {
    var count: Int
    var paused: Int
    var players: [AdminComputerPlayer]
}

struct AdminComputerPlayer: Decodable, Sendable, Identifiable, Hashable {
    var id: String
    var key: String
    var name: String
    var country: String
    var cash: Double
    var runs: Int
    var lastRun: Double?
    var paused: Bool
    var listings: Int
    var assets: Double
}

struct AdminComputerListing: Decodable, Sendable, Identifiable, Hashable {
    var id: String
    var kind: String
    var good: String?
    var quantity: Int
    var unitPrice: Double
    var currency: String
    var expires: Double
}
