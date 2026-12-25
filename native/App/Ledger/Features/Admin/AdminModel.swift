import Foundation
import Observation
import Simulation

@MainActor @Observable
final class AdminModel {
    private(set) var console: AdminConsole?
    private(set) var audit: [AuditEntry] = []
    private(set) var rules: [WorldRule] = []
    private(set) var confirmations: [PendingConfirmation] = []
    private(set) var computers: AdminComputerPlayers?
    private(set) var computersUnavailable = false
    private(set) var launch: LaunchConfig?
    private(set) var crashes: [CrashBuild] = []
    private(set) var usage: AdminUsageReport?
    private(set) var health: AdminHealth?
    private(set) var activity: AdminActivity?
    private(set) var reports: AdminReports?
    private(set) var today: AdminToday?
    private(set) var closedReports: AdminReports?
    private(set) var ceiling: AdminCeilingList?
    private(set) var loading = false
    private(set) var busy = false
    private(set) var noOlder = false
    var failure: String?
    var saved: String?

    static let pageSize = 50

    private var server: SupabaseOnlineService? { StoreSession.shared.adminServer }

    private func text(_ error: Error) -> String { (error as? LocalizedError)?.errorDescription ?? "That did not work. Try again." }

    func load() async {
        guard let server else { failure = "The server does not list this account as an administrator."; return }
        loading = true
        defer { loading = false }
        do {
            let c: AdminConsole = try await server.adminConsole()
            console = c
            audit = c.audit
            noOlder = c.audit.count < Self.pageSize
            let world: AdminSnapshot = try await server.adminSnapshot()
            rules = world.rules
            confirmations = world.confirmations
            launch = try await server.adminLaunchConfig()
            crashes = try await server.adminCrashes()
        } catch {
            failure = text(error)
        }
        do {
            usage = try await server.adminUsageReport()
            health = try await server.adminHealth()
            activity = try await server.adminActivity()
            reports = try await server.adminReports(open: true)
        } catch {
            failure = text(error)
        }
        today = try? await server.adminToday()
        do {
            computers = try await server.adminComputerPlayers()
            computersUnavailable = false
        } catch {
            computersUnavailable = true
        }
    }

    @discardableResult
    func setRule(_ r: WorldRule, to value: Double, reason: String) async -> Bool {
        await change(r.label + " is now " + r.text(value) + ".") { (s: SupabaseOnlineService) in
            try await s.adminSetRule(key: r.key, value: value, reason: reason)
        }
    }

    @discardableResult
    func decide(_ c: PendingConfirmation, approve: Bool, reason: String) async -> Bool {
        await change(approve ? "Confirmed: " + c.summary + "." : "Rejected: " + c.summary + ".") { (s: SupabaseOnlineService) in
            try await s.adminDecide(id: c.id, approve: approve, reason: reason)
        }
    }

    func loadClosedReports() async {
        guard let server else { return }
        do { closedReports = try await server.adminReports(open: false) } catch { failure = text(error) }
    }

    func loadCeiling() async {
        guard let server else { return }
        do { ceiling = try await server.adminGrowthCeiling() } catch { failure = text(error) }
    }

    @discardableResult
    func actOnReport(_ r: AdminReport, _ action: AdminReportAction, content: AdminReport.Written? = nil) async -> Bool {
        await change(action.done) { (s: SupabaseOnlineService) in
            try await s.adminReportAct(r.id, action: action.rawValue, kind: content?.kind, ref: content?.ref)
        }
    }

    @discardableResult
    func setComputerPaused(_ p: AdminComputerPlayer, _ paused: Bool, reason: String) async -> Bool {
        await change(p.name + (paused ? " is paused." : " is running.")) { (s: SupabaseOnlineService) in
            try await s.adminComputerPlayerPause(p.id, paused: paused, reason: reason)
        }
    }

    @discardableResult
    func setAllComputersPaused(_ paused: Bool, reason: String) async -> Bool {
        await change(paused ? "All computer players are paused." : "All computer players are running.") { (s: SupabaseOnlineService) in
            try await s.adminComputerPlayersPauseAll(paused: paused, reason: reason)
        }
    }

    func computerListings(_ p: AdminComputerPlayer) async -> [AdminComputerListing] {
        guard let server else { return [] }
        do { return try await server.adminComputerPlayerListings(p.id) } catch {
            failure = text(error)
            return []
        }
    }

    @discardableResult
    private func change(_ done: String, _ call: (SupabaseOnlineService) async throws -> Void) async -> Bool {
        guard let server else { failure = "The server does not list this account as an administrator."; return false }
        busy = true
        defer { busy = false }
        do {
            try await call(server)
            failure = nil
            saved = done
            await load()
            return true
        } catch {
            saved = nil
            failure = text(error)
            return false
        }
    }

    @discardableResult
    func setPrice(_ p: AdminPrice, to price: Int?, name: String) async -> Bool {
        busy = true
        let ok: Bool = await StoreSession.shared.setPrice(kind: p.kind, id: p.id, price: price)
        busy = false
        if ok {
            failure = nil
            saved = price.map { (n: Int) -> String in name + " now costs " + StoreText.gold(n) + "." } ?? name + " is back at the catalogue price."
            await load()
        } else {
            saved = nil
            failure = StoreSession.shared.problem ?? "The price was not saved."
        }
        return ok
    }

    @discardableResult
    func setLimit(_ o: AdminOffer, cap: Int?, period: String?, name: String) async -> Bool {
        let done: String = cap.map { (n: Int) -> String in name + ": \(n) a " + (period ?? "day") + "." } ?? name + " has no limit now."
        return await change(done) { (s: SupabaseOnlineService) in
            let data: Data = try await s.adminSetLimit(kind: o.kind, id: o.id, cap: cap, period: period)
            StoreSession.shared.adoptAdminAnswer(data)
        }
    }

    func createGift(_ draft: AdminGiftDraft) async -> String? {
        var code: String?
        await change("Gift code made. Copy it now: it is shown only this once.") { (s: SupabaseOnlineService) in
            code = try await s.adminCreateGift(draft).code
        }
        return code
    }

    @discardableResult
    func setLaunch(_ config: LaunchConfig) async -> Bool {
        await change("Launch settings saved.") { (s: SupabaseOnlineService) in try await s.adminSetLaunchConfig(config) }
    }

    func findPlayers(_ query: String) async -> [AdminPlayer] {
        guard let server else { return [] }
        do {
            failure = nil
            return try await server.adminFindPlayers(query)
        } catch {
            failure = text(error)
            return []
        }
    }

    @discardableResult
    func grant(_ player: AdminPlayer, gold: Int, item: String?, box: String?, boxes: Int, reason: String) async -> Bool {
        await change("Sent to " + player.name + ".") { (s: SupabaseOnlineService) in
            try await s.adminGrant(player: player.id, gold: gold, item: item, box: box, boxes: boxes, reason: reason)
        }
    }

    @discardableResult
    func forceEvent(_ set: String?, name: String) async -> Bool {
        await change(set == nil ? "Back to the rotation." : name + " is on your account now. Other players keep the rotation.") { (s: SupabaseOnlineService) in
            let data: Data = try await s.adminForceEvent(set)
            StoreSession.shared.adoptAdminAnswer(data)
        }
    }

    @discardableResult
    func selfTool(_ action: String, amount: Int?, done: String) async -> Bool {
        await change(done) { (s: SupabaseOnlineService) in
            let data: Data = try await s.adminSelf(action, amount: amount)
            StoreSession.shared.adoptAdminAnswer(data)
        }
    }

    func loadOlder() async {
        guard let server, let last = audit.last?.id else { return }
        busy = true
        defer { busy = false }
        do {
            let more: [AuditEntry] = try await server.adminAudit(before: last, limit: Self.pageSize)
            if more.count < Self.pageSize { noOlder = true }
            audit.append(contentsOf: more)
        } catch {
            failure = text(error)
        }
    }
}
