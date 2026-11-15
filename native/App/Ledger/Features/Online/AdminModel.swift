import Foundation
import Observation
import Simulation

/// What the Admin app shows and every change it sends. The server refuses each call for accounts that are not
/// administrators and writes every change to the audit log; answers that carry the store state are adopted at once.
@MainActor @Observable
final class AdminModel {
    private(set) var console: AdminConsole?
    private(set) var audit: [AuditEntry] = []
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
        } catch {
            failure = text(error)
        }
    }

    /// Runs one change, shows `done` when it worked and loads the console again.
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

    // MARK: Prices and limits

    /// A new price for every player; nil goes back to the catalogue price.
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

    // MARK: Gift codes and grants

    /// Makes a gift code and returns its plain code, which is shown once and never stored.
    func createGift(_ draft: AdminGiftDraft) async -> String? {
        var code: String?
        await change("Gift code made. Copy it now: it is shown only this once.") { (s: SupabaseOnlineService) in
            code = try await s.adminCreateGift(draft).code
        }
        return code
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

    // MARK: Events and own-account tools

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

    // MARK: Audit log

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
