import Businesses
import Events
import Foundation
import GameCore
import OnlineLogic

// Startups funded by players through the server. Every startup, investment and resale lives there and money moves only as
// settlements the game books; the device market answers only while no player is signed in.
final class SupabaseStartupMarketService: StartupMarketService, @unchecked Sendable {
    var onChange: (() -> Void)?

    private let online: SupabaseOnlineService
    var device: MockStartupMarketService {
        didSet { device.onChange = { [weak self] in self?.onChange?() } }
    }
    private let lock = NSLock()

    private var isLive = false
    private var signedIn = false
    private var rows: [CrowdStartup] = []
    private var holdings: [CrowdHolding] = []
    private var onOffer: [String: Double] = [:]
    private var ownOffers: [String: [String]] = [:]
    private var offerRows: [String: [StartupShareOffer]] = [:]
    private var linkKey = ""
    private var weeks: Int?
    private var events: [StartupMarketEvent] = []
    private var reported: [String: String] = [:]

    init(online: SupabaseOnlineService, device: MockStartupMarketService = MockStartupMarketService()) {
        self.online = online
        self.device = device
        device.onChange = { [weak self] in self?.onChange?() }
    }

    var live: Bool { lock.withLock { isLive } }
    var serverAuthoritative: Bool { lock.withLock { signedIn } }
    var accountWeeks: Int? { lock.withLock { isLive ? weeks : nil } }
    var hasActivity: Bool { live || (!serverAuthoritative && device.hasActivity) }
    var myLinkKeys: Set<String> {
        lock.withLock { () -> Set<String> in isLive ? (linkKey.isEmpty ? [CrowdStartups.me] : [CrowdStartups.me, linkKey]) : (signedIn ? [CrowdStartups.me] : device.myLinkKeys) }
    }

    // MARK: Reading

    func startups() -> [CrowdStartup] {
        let list: [CrowdStartup]? = lock.withLock { isLive ? rows : nil }
        return list ?? (serverAuthoritative ? [] : device.startups())
    }

    func startup(_ id: String) -> CrowdStartup? {
        let found: (Bool, CrowdStartup?) = lock.withLock { (isLive, rows.first { (s: CrowdStartup) -> Bool in s.id == id }) }
        return found.0 ? found.1 : (serverAuthoritative ? nil : device.startup(id))
    }

    func myHoldings() -> [CrowdHolding] {
        let list: [CrowdHolding]? = lock.withLock { isLive ? holdings : nil }
        return list ?? (serverAuthoritative ? [] : device.myHoldings())
    }

    func offers(startupID: String) -> [StartupShareOffer] {
        let list: [StartupShareOffer]? = lock.withLock { isLive ? (offerRows[startupID] ?? []) : nil }
        return list ?? (serverAuthoritative ? [] : device.offers(startupID: startupID))
    }

    func offered(startupID: String) -> Double { lock.withLock { onOffer[startupID] ?? 0 } }

    func advance(today: Int, scale: Double, own: [String: CrowdStartups.Progress]) -> [StartupMarketEvent] {
        guard live else { return serverAuthoritative ? [] : device.advance(today: today, scale: scale, own: own) }
        return lock.withLock { () -> [StartupMarketEvent] in
            let out: [StartupMarketEvent] = events
            events = []
            return out
        }
    }

    // MARK: Server

    private func signedOut(_ error: Error) -> Bool { (error as? OnlineError) == .notSignedIn }

    /// Reads the market of the player's home currency, with what they founded and hold anywhere; changes to startups they
    /// backed are kept as events for the next week's round.
    func refresh(currency: String, today: Int) async {
        guard await online.signedInUserID() != nil else {
            lock.withLock {
                isLive = false
                signedIn = false
            }
            onChange?()
            return
        }
        lock.withLock { signedIn = true }
        do {
            let data: Data = try await online.rpcData("startup_market", ["p_currency": currency])
            let m: StartupMarketRow = try await online.decode(StartupMarketRow.self, data)
            let fresh: [CrowdStartup] = m.startups.map { (r: StartupRow) -> CrowdStartup in Self.startup(r, today: today) }
            let held: [CrowdHolding] = m.holdings.map { (h: StartupHoldingRow) -> CrowdHolding in Self.holding(h, today: today) }
            lock.withLock {
                if isLive { events += Self.changes(from: rows, to: fresh) }
                rows = fresh
                holdings = held
                onOffer = Dictionary(m.holdings.map { (h: StartupHoldingRow) -> (String, Double) in (h.startupID, h.offered) }, uniquingKeysWith: { (a: Double, _: Double) -> Double in a })
                ownOffers = Dictionary(grouping: m.myOffers, by: { (o: StartupOwnOfferRow) -> String in o.startupID }).mapValues { (l: [StartupOwnOfferRow]) -> [String] in l.map { $0.id } }
                linkKey = m.myLinkKey
                weeks = m.accountWeeks
                isLive = true
            }
            onChange?()
        } catch {
            if signedOut(error) {
                lock.withLock {
                    isLive = false
                    signedIn = false
                }
                onChange?()
            }
        }
    }

    /// Milestones reached and startups that failed among the ones the player backed, as the game tells them.
    static func changes(from old: [CrowdStartup], to new: [CrowdStartup]) -> [StartupMarketEvent] {
        var out: [StartupMarketEvent] = []
        for n in new where n.founderID != CrowdStartups.me {
            guard let o = old.first(where: { (x: CrowdStartup) -> Bool in x.id == n.id }) else { continue }
            let mine: [CrowdStartupRules.Investment] = o.investments.filter { (i: CrowdStartupRules.Investment) -> Bool in i.investorID == CrowdStartups.me }
            guard !mine.isEmpty else { continue }
            if (n.status == .failed || n.status == .closed) && (o.status == .raising || o.status == .live) {
                let back: Double = mine.filter { (i: CrowdStartupRules.Investment) -> Bool in !i.released && !i.refunded }.reduce(0) { $0 + $1.amount }
                out.append(.failed(startupID: n.id, name: n.name, mine: false, refunded: back))
            } else if n.milestones > o.milestones, mine.contains(where: { (i: CrowdStartupRules.Investment) -> Bool in i.stage == o.milestones }) {
                out.append(.milestone(startupID: n.id, name: n.name, stage: o.milestones, mine: false))
            }
        }
        return out
    }

    private func replace(_ s: CrowdStartup) {
        lock.withLock {
            if let i = rows.firstIndex(where: { (x: CrowdStartup) -> Bool in x.id == s.id }) { rows[i] = s } else { rows.insert(s, at: 0) }
        }
        onChange?()
    }

    func list(_ s: CrowdStartup, currency: String, today: Int) async throws -> CrowdStartup {
        guard let cid = s.companyID else { throw OnlineError.rejected("That startup has no company.") }
        let params: [String: Any] = ["p_company_key": "own.\(cid)", "p_name": s.name, "p_trade": s.trade, "p_pitch": s.pitch, "p_plan_cost": s.plan.cost,
                                     "p_founder_put_in": s.plan.founderPutIn, "p_currency": currency]
        let data: Data = try await online.rpcData("list_startup", params)
        let listed: CrowdStartup = Self.startup(try await online.decode(StartupRow.self, data), today: today)
        replace(listed)
        return listed
    }

    func invest(_ s: CrowdStartup, amount: Double, currency: String, today: Int) async -> WriteResult {
        let spec = WriteSpec(op: "invest_in_startup", args: ["startup": .string(s.id), "amount": .number(amount), "currency": .string(currency)],
                             label: "Investment in \(s.name)", scope: "invest:\(s.id)", overlay: .figure(delta: amount), needsLiveLink: true)
        let result: WriteResult = await OnlineActions.shared.perform(spec)
        await refresh(currency: currency, today: today)
        return result
    }

    func buy(_ o: StartupShareOffer, currency: String, today: Int) async -> WriteResult {
        let spec = WriteSpec(op: "buy_startup_offer", args: ["offer": .string(o.id), "currency": .string(currency)],
                             label: "Shares bought", scope: "offer:\(o.id)", needsLiveLink: true)
        let result: WriteResult = await OnlineActions.shared.perform(spec)
        if case .done = result { lock.withLock { offerRows[o.startupID]?.removeAll { (x: StartupShareOffer) -> Bool in x.id == o.id } } }
        await refresh(currency: currency, today: today)
        return result
    }

    func offer(_ s: CrowdStartup, percent: Double, price: Double, today: Int) async throws {
        let params: [String: Any] = ["p_startup": s.id, "p_percent": percent, "p_price": price.rounded(), "p_ref": UUID().uuidString]
        let data: Data = try await online.rpcData("offer_startup_shares", params)
        let id: String = (try? await online.decode(String.self, data)) ?? ""
        lock.withLock {
            onOffer[s.id, default: 0] += percent
            if !id.isEmpty { ownOffers[s.id, default: []].append(id) }
        }
        onChange?()
    }

    func cancelOffers(startupID: String) async throws {
        let ids: [String] = lock.withLock { ownOffers[startupID] ?? [] }
        for id in ids { _ = try await online.rpcData("cancel_startup_offer", ["p_offer": id]) }
        lock.withLock {
            ownOffers[startupID] = nil
            onOffer[startupID] = nil
        }
        onChange?()
    }

    func loadOffers(startupID: String) async {
        guard live, let data = try? await online.rpcData("startup_offers_for", ["p_startup": startupID]),
              let list = try? await online.decode([StartupOfferRow].self, data) else { return }
        let mapped: [StartupShareOffer] = list.map { (r: StartupOfferRow) -> StartupShareOffer in
            let h = CrowdHolding(startupID: r.startupID, ownerID: r.sellerID, linkKey: r.sellerLinkKey, percent: r.percent, paid: r.paid, boughtDay: 0)
            return StartupShareOffer(id: r.id, startupID: r.startupID, sellerID: r.sellerID, sellerName: r.sellerName ?? "A player", sellerLinkKey: r.sellerLinkKey,
                                     holding: h, percent: r.percent, price: r.price)
        }
        lock.withLock { offerRows[startupID] = mapped }
        onChange?()
    }

    /// The founder's company as the game runs it: a reached milestone and the value figures go to the server once a week.
    func report(_ s: CrowdStartup, progress p: CrowdStartups.Progress) async {
        let key: String = "\(p.milestones):\(Int(p.assets.rounded())):\(Int(p.weeklyProfit.rounded()))"
        guard lock.withLock({ reported[s.id] }) != key else { return }
        let params: [String: Any] = ["p_startup": s.id, "p_milestones": min(3, max(s.milestones, p.milestones)), "p_assets": max(0, p.assets.rounded()),
                                     "p_weekly_profit": p.weeklyProfit.rounded()]
        guard let data = try? await online.rpcData("report_startup_progress", params), let row = try? await online.decode(StartupRow.self, data) else { return }
        let today: Int = s.createdDay + Int((row.createdDays * 7).rounded())
        replace(Self.startup(row, today: today))
        if row.milestones >= p.milestones { lock.withLock { reported[s.id] = key } }
    }

    func closed(_ s: CrowdStartup) async {
        guard (try? await online.rpcData("report_startup_closed", ["p_startup": s.id])) != nil else { return }
        var gone: CrowdStartup = s
        gone.status = .failed
        replace(gone)
    }

    // MARK: Shapes

    static func startup(_ r: StartupRow, today: Int) -> CrowdStartup {
        let companyID: Int? = r.companyKey.flatMap { (k: String) -> Int? in k.hasPrefix("own.") ? Int(k.dropFirst(4)) : nil }
        var s = CrowdStartup(id: r.id, name: r.name, trade: r.trade, pitch: r.pitch, founderID: r.mine ? CrowdStartups.me : r.founderID,
                             founderName: r.mine ? "You" : (r.founderName ?? "A player"), founderLinkKey: r.mine ? CrowdStartups.me : (r.founderLinkKey ?? r.founderID),
                             founderExits: r.founderExits, founderFails: r.founderFails, plan: CrowdStartupRules.Plan(cost: r.planCost, founderPutIn: r.founderPutIn),
                             createdDay: today - days(r.createdDays), companyID: companyID)
        s.milestones = r.milestones
        s.stageOpenedDay = today - days(r.stageDays)
        s.status = CrowdStartupRules.Status(rawValue: r.status) ?? .closed
        s.assets = r.assets
        s.weeklyProfit = r.weeklyProfit
        s.serverViral = r.viral
        s.investments = r.lines.enumerated().map { (pair: (offset: Int, element: StartupLineRow)) -> CrowdStartupRules.Investment in
            let l: StartupLineRow = pair.element
            let who: String = l.mine ? CrowdStartups.me : "others"
            var inv = CrowdStartupRules.Investment(id: "\(r.id)-\(pair.offset)", investorID: who, linkKey: who, stage: l.stage, amount: l.amount, percent: l.percent,
                                                   day: today - days(l.days))
            inv.released = l.released
            inv.refunded = l.refunded
            return inv
        }
        return s
    }

    static func holding(_ h: StartupHoldingRow, today: Int) -> CrowdHolding {
        let left: Int = Int((h.lockDaysLeft * 7).rounded(.up))
        return CrowdHolding(startupID: h.startupID, ownerID: CrowdStartups.me, linkKey: CrowdStartups.me, percent: h.percent, paid: h.paid,
                            boughtDay: today + left - CrowdStartupRules.lockWeeks * 7)
    }

    /// Real days on the server are game weeks on the device.
    private static func days(_ realDays: Double) -> Int { Int((max(0, realDays) * 7).rounded()) }
}

struct StartupLineRow: Decodable, Equatable {
    var stage: Int
    var mine: Bool
    var released: Bool
    var refunded: Bool
    var amount: Double
    var percent: Double
    var days: Double
}

struct StartupRow: Decodable, Equatable {
    var id: String
    var name: String
    var trade: String
    var pitch: String
    var founderID: String
    var founderName: String?
    var founderLinkKey: String?
    var founderExits: Int
    var founderFails: Int
    var planCost: Double
    var founderPutIn: Double
    var milestones: Int
    var status: String
    var assets: Double
    var weeklyProfit: [Double]
    var viral: Bool
    var mine: Bool
    var companyKey: String?
    var stageDays: Double
    var createdDays: Double
    var lines: [StartupLineRow]
}

struct StartupHoldingRow: Decodable, Equatable {
    var startupID: String
    var percent: Double
    var paid: Double
    var lockDaysLeft: Double
    var offered: Double
}

struct StartupOwnOfferRow: Decodable, Equatable {
    var id: String
    var startupID: String
    var percent: Double
    var price: Double
}

struct StartupMarketRow: Decodable, Equatable {
    var startups: [StartupRow]
    var holdings: [StartupHoldingRow]
    var myOffers: [StartupOwnOfferRow]
    var accountWeeks: Int
    var myLinkKey: String
}

struct StartupOfferRow: Decodable, Equatable {
    var id: String
    var startupID: String
    var sellerID: String
    var sellerName: String?
    var sellerLinkKey: String
    var percent: Double
    var price: Double
    var paid: Double
}
