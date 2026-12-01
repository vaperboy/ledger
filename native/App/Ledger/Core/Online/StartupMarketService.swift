import Foundation
import SwiftUI
import GameCore
import Countries
import Businesses
import Finance
import Events
import Simulation

typealias CrowdStartup = CrowdStartupRules.Startup
typealias CrowdHolding = CrowdStartupRules.Holding

struct StartupShareOffer: Identifiable, Equatable {
    var id: String
    var startupID: String
    var sellerID: String
    var sellerName: String
    var sellerLinkKey: String
    var holding: CrowdHolding
    var percent: Double
    var price: Double
}

struct StartupBuyer: Equatable {
    var id: String
    var name: String
    var linkKey: String
    var accountWeeks: Int
}

enum StartupMarketEvent: Equatable {
    case milestone(startupID: String, name: String, stage: Int, mine: Bool)
    case failed(startupID: String, name: String, mine: Bool, refunded: Double)
    case refund(startupID: String, name: String, amount: Double)
    case viral(startupID: String, name: String, mine: Bool)
}

/// What every startup market can read: the one on the device and the one on the server.
protocol StartupMarketService: AnyObject {
    var onChange: (() -> Void)? { get set }
    var myLinkKeys: Set<String> { get }
    var hasActivity: Bool { get }

    func startups() -> [CrowdStartup]
    func startup(_ id: String) -> CrowdStartup?
    func myHoldings() -> [CrowdHolding]
    func offers(startupID: String) -> [StartupShareOffer]

    func advance(today: Int, scale: Double, own: [String: CrowdStartups.Progress]) -> [StartupMarketEvent]
}

/// The result of an action on the startup market, in words for the player.
enum StartupMarketResult: Equatable {
    case done(String)
    case refused(String)
}

@MainActor
final class StartupMarketStore: ObservableObject {
    static let shared = StartupMarketStore()
    static let storageKey = "startupMarket.v1"

    @Published private(set) var revision = 0
    @Published private(set) var busy = false
    var service: StartupMarketService {
        didSet { service.onChange = { [weak self] in self?.touch() }; touch() }
    }

    init(service: StartupMarketService = MockStartupMarketService()) {
        self.service = service
        service.onChange = { [weak self] in self?.touch() }
    }

    private func touch() { DispatchQueue.main.async { [weak self] in self?.revision += 1 } }

    /// The server market while it answers for a signed-in player; nil when the device market stands in.
    var server: SupabaseStartupMarketService? { (service as? SupabaseStartupMarketService).flatMap { (s: SupabaseStartupMarketService) -> SupabaseStartupMarketService? in s.live ? s : nil } }
    private var device: MockStartupMarketService? { (service as? MockStartupMarketService) ?? (service as? SupabaseStartupMarketService)?.device }

    func attach(_ mock: MockOnlineService) async {
        let data = await mock.extensionData(for: Self.storageKey)
        await MainActor.run {
            let fresh = MockStartupMarketService(restoring: data, save: { d in Task { await mock.setExtensionData(d, for: StartupMarketStore.storageKey) } })
            if let s = service as? SupabaseStartupMarketService {
                if !s.device.hasActivity { s.device = fresh }
                return
            }
            guard !service.hasActivity else { return }
            service = fresh
        }
    }

    /// The account's age in game weeks: on a server the real age of the account, where one real day is one game week.
    func accountWeeks(_ e: GameEngine) -> Int { server?.accountWeeks ?? e.state.week }
    static func today(_ e: GameEngine) -> Int { e.state.week * 7 + e.state.day }

    /// Online the country's president sets this rate on the server; offline the country's own rule applies.
    func gainsRate(_ e: GameEngine) -> Double { ServerWorldRates.gainsTax ?? e.context.homeCountry(e.state).capitalGainsTax }

    static func isMine(_ s: CrowdStartup) -> Bool { s.founderID == CrowdStartups.me }

    /// The crowd listing of one of the player's own companies, if it is open to investors.
    func listing(companyID: Int) -> CrowdStartup? {
        service.startups().first { (s: CrowdStartup) -> Bool in s.companyID == companyID && Self.isMine(s) && (s.status == .raising || s.status == .live) }
    }

    // MARK: Weeks

    /// Runs each closed game week and whenever a startup screen opens: milestones, refunds and releases happen without the player looking.
    func sync(_ store: GameStore) {
        guard let e = store.engine else { return }
        if let s = service as? SupabaseStartupMarketService {
            Task { @MainActor in await syncServer(store, s) }
            if s.live { return }
        }
        let scale: Double = max(0.05, e.homeCurrency.scaledPrice(100_000) / 100_000)
        var own: [String: CrowdStartups.Progress] = [:]
        for st in service.startups() where Self.isMine(st) {
            if let cid = st.companyID, let p = CrowdStartups.progress(e.state, companyID: cid) { own[st.id] = p }
        }
        let today = Self.today(e)
        let events = service.advance(today: today, scale: scale, own: own)
        applyOwn(store, own: own, today: today, cur: e.homeCurrency)
        for ev in events { tell(store, ev, e.homeCurrency) }
    }

    private func syncServer(_ store: GameStore, _ s: SupabaseStartupMarketService) async {
        guard let e = store.engine else { return }
        let today: Int = Self.today(e)
        await s.refresh(currency: e.homeCurrency.country.currencyCode, today: today)
        guard s.live, let now = store.engine else { return }
        for st in s.startups() where Self.isMine(st) && (st.status == .raising || st.status == .live) {
            guard let cid = st.companyID else { continue }
            if let p = CrowdStartups.progress(now.state, companyID: cid), p.alive {
                await s.report(st, progress: p)
            } else {
                await s.closed(st)
            }
        }
        for ev in s.advance(today: today, scale: 1, own: [:]) { tell(store, ev, now.homeCurrency) }
    }

    private func applyOwn(_ store: GameStore, own: [String: CrowdStartups.Progress], today: Int, cur: Currency) {
        for var st in service.startups() where Self.isMine(st) && (st.status == .raising || st.status == .live) {
            guard let p = own[st.id] else { continue }
            var changed = false
            if !p.alive {
                let back = CrowdStartupRules.fail(&st)
                device?.update(st)
                store.tell("\(st.name) has closed", "The money still held in escrow, \(cur.tidyShort(back.reduce(0) { $0 + $1.amount })), goes back to the investors. What was already released is lost.", tone: "bad")
                continue
            }
            while st.milestones < p.milestones && st.milestones < 3 {
                let stage = st.milestones
                let released = store.act { (eng: inout GameEngine) -> Double in
                    var r = 0.0
                    eng.update { s, _, _ in r = CrowdStartups.reachMilestone(&s, startup: &st, today: today) }
                    return r
                } ?? 0
                changed = true
                store.tell(CrowdStartupRules.milestoneNames[stage],
                           released > 0 ? "\(cur.tidyShort(released)) of investors' money moves from escrow to \(st.name). Their shares join the cap table, so your share shrinks." : "No investor money was waiting for this stage.", tone: "good")
            }
            st.assets = p.assets
            if today % 7 == 0 || st.weeklyProfit.isEmpty { st.weeklyProfit.append(p.weeklyProfit) } else { st.weeklyProfit[st.weeklyProfit.count - 1] = p.weeklyProfit }
            st.weeklyProfit = Array(st.weeklyProfit.suffix(CrowdStartupRules.recentProfitWeeks))
            if changed || st != service.startup(st.id) { device?.update(st) }
        }
    }

    private func tell(_ store: GameStore, _ ev: StartupMarketEvent, _ cur: Currency) {
        switch ev {
        case .milestone(_, let name, let stage, let mine):
            if !mine { store.tell("\(name): \(CrowdStartupRules.milestoneNames[stage].lowercased())", "The money held in escrow for this stage went to the founder.", tone: "good") }
        case .failed(_, let name, let mine, let refunded):
            if !mine { store.tell("\(name) has failed", refunded > 0 ? "\(cur.tidyShort(refunded)) still in escrow comes back to you. What was already released is lost, and your shares are worth nothing." : "Your shares are worth nothing.", tone: "bad") }
        case .refund(_, let name, let amount):
            _ = store.act { $0.update { s, _, _ in CrowdStartups.settleRefunds(&s, [(CrowdStartups.me, amount)], startupName: name) } }
        case .viral(_, let name, let mine):
            if mine { store.tell("\(name) is going viral", "Many players invested in a short time, so more people see it. Visibility is all it brings: it adds no money and no extra value.", tone: "good") }
        }
    }

    // MARK: Actions

    private func run(_ body: () async -> StartupMarketResult) async -> StartupMarketResult {
        busy = true
        defer { busy = false }
        return await body()
    }

    /// Books on the device what the server settled: the money of a server action reaches the game this way, once.
    private func settle(_ store: GameStore, _ online: OnlineSession?) async {
        await online?.syncWorld(store: store)
    }

    /// Opens a startup: the company is founded on the device, then listed for other players to back.
    func found(_ store: GameStore, online: OnlineSession?, sector: String, product: String, model: String, who: String, seed: Double, planFactor: Double, pitch: String) async -> StartupMarketResult {
        guard let e = store.engine else { return .refused("The game is not ready.") }
        let weeks: Int = accountWeeks(e), today: Int = Self.today(e)
        let text: String = String(pitch.trimmingCharacters(in: .whitespacesAndNewlines).prefix(CrowdStartupRules.pitchLimit))
        let onServer: Bool = server != nil
        var out: CrowdStartups.FoundOutcome?
        _ = store.act { (eng: inout GameEngine) -> Bool in
            eng.update { s, d, c in
                out = CrowdStartups.found(&s, name: nil, sector: sector, product: product, model: model, who: who, seedMultiple: seed, planFactor: planFactor,
                                          pitch: text, accountWeeks: weeks, level: PlayerLevel.info(s).level, today: today, payEntry: !onServer, data: d, context: c)
            }
            return true
        }
        switch out {
        case .ok(let st)?:
            if onServer { return await list(store, online: online, st) }
            device?.list(st)
            return .done("\(st.name) is open. Investors can fund \(CrowdStartupRules.stageNames[0].lowercased()) now; the money is released when it opens.")
        case .refused(let why)?:
            return .refused(why)
        case nil:
            return .refused("The game is not ready.")
        }
    }

    /// Lists a founded startup for other players to back. On the server the entry cost leaves as a settlement.
    func list(_ store: GameStore, online: OnlineSession?, _ st: CrowdStartup) async -> StartupMarketResult {
        guard let s = server, let e = store.engine else { device?.list(st); return .done("\(st.name) is open to investors.") }
        return await run {
            do {
                let listed: CrowdStartup = try await s.list(st, currency: e.homeCurrency.country.currencyCode, today: Self.today(e))
                await settle(store, online)
                return .done("\(listed.name) is open. Other players can fund \(CrowdStartupRules.stageNames[0].lowercased()) now; the money is released when it opens.")
            } catch {
                return .refused(OnlineWords.friendly(error) + " The company is yours; open it to investors from its card when the server answers.")
            }
        }
    }

    /// Opens a founded startup that is not listed yet, paying the entry cost.
    func open(_ store: GameStore, online: OnlineSession?, companyID: Int, planFactor: Double, pitch: String) async -> StartupMarketResult {
        guard let e = store.engine, let f = Startups.founded(e.state, id: companyID), f.live else { return .refused("That startup is no longer running.") }
        let plan = CrowdStartupRules.Plan(cost: max(1, f.invested) * planFactor, founderPutIn: max(1, f.invested))
        guard plan.valid else { return .refused("That plan is not allowed: you put in at least a third of it yourself.") }
        let gate = CrowdStartupRules.foundGate(accountWeeks: accountWeeks(e), level: PlayerLevel.info(e.state).level)
        if !gate.allowed { return .refused(gate.reasons.joined(separator: " ")) }
        let entry: Double = Self.entryCost(e, plan: plan)
        guard Payments.liquid(e.state) >= entry else { return .refused("You need \(e.homeCurrency.tidyShort(entry)) in cash for the entry cost.") }
        let st = CrowdStartup(id: "S\(companyID)", name: f.name, trade: f.sectorName, pitch: String(pitch.prefix(CrowdStartupRules.pitchLimit)), founderID: CrowdStartups.me,
                              founderName: "You", founderLinkKey: CrowdStartups.me, founderExits: e.founderRecord.exits, founderFails: e.founderRecord.fails,
                              plan: plan, createdDay: Self.today(e), companyID: companyID)
        if server == nil {
            _ = store.act { $0.update { s, _, _ in Payments.playerPays(&s, entry, label: "Startup entry cost", companyID: companyID) } }
        }
        return await list(store, online: online, st)
    }

    static func entryCost(_ e: GameEngine, plan: CrowdStartupRules.Plan) -> Double {
        max(e.homeCurrency.scaledPrice(CrowdStartupRules.entryCostReference), plan.cost * CrowdStartupRules.entryCostPlanShare).rounded()
    }

    func invest(_ store: GameStore, online: OnlineSession?, startupID: String, amount: Double) async -> StartupMarketResult {
        guard let e = store.engine, let st = service.startup(startupID) else { return .refused("This startup is gone.") }
        let cur: Currency = e.homeCurrency
        let weeks: Int = accountWeeks(e), today: Int = Self.today(e)
        let keys: Set<String> = service.myLinkKeys
        let amt: Double = amount.rounded()
        guard case .ok(let q) = CrowdStartupRules.investCheck(st, investorID: CrowdStartups.me, linkKeys: keys, accountWeeks: weeks, amount: amt, today: today) else {
            if case .refused(let r) = CrowdStartupRules.investCheck(st, investorID: CrowdStartups.me, linkKeys: keys, accountWeeks: weeks, amount: amt, today: today) { return .refused(r.message) }
            return .refused("Choose an amount.")
        }
        guard Payments.liquid(e.state) >= amt else { return .refused("You do not have that much in cash.") }
        let words: String = String(format: "%@ is in escrow for %.2f%% of the startup. It is released when %@. You cannot resell for %d game weeks.",
                                   cur.tidyShort(amt), q.percent, q.releasedAtMilestone.lowercased(), CrowdStartupRules.lockWeeks)
        if let s = server {
            return await run {
                let spec = WriteSpec(op: "invest_in_startup", args: ["p_startup": st.id, "p_amount": amt], label: "Invest in \(st.name)", scope: "invest:\(st.id)",
                                     needsLiveLink: true, expiresAt: nil)
                let result: WriteResult = await OnlineActions.shared.perform(spec) { (key: String) -> Bool in
                    try await s.invest(st, amount: amt, currency: cur.country.currencyCode, today: today, key: key)
                }
                switch result {
                case .rolledBack(let why): return .refused(why)
                case .pending, .done:
                    await settle(store, online)
                    return .done(words)
                }
            }
        }
        var st2: CrowdStartup = st
        var out: CrowdStartups.InvestOutcome?
        _ = store.act { (eng: inout GameEngine) -> Bool in
            eng.update { s, _, _ in out = CrowdStartups.invest(&s, startup: &st2, linkKeys: keys, accountWeeks: weeks, amount: amt, today: today) }
            return true
        }
        switch out {
        case .ok(_, let holding)?:
            device?.commitInvestment(st2, holding: holding)
            return .done(words)
        case .refused(let why)?: return .refused(why)
        case nil: return .refused("The game is not ready.")
        }
    }

    func buy(_ store: GameStore, online: OnlineSession?, offer o: StartupShareOffer) async -> StartupMarketResult {
        guard let e = store.engine, let st = service.startup(o.startupID) else { return .refused("These shares are no longer for sale.") }
        let cur: Currency = e.homeCurrency
        let weeks: Int = accountWeeks(e), today: Int = Self.today(e)
        let keys: Set<String> = service.myLinkKeys
        let rate: Double = gainsRate(e)
        switch CrowdStartupRules.saleCheck(st, holding: o.holding, percent: o.percent, price: o.price, buyerID: CrowdStartups.me, buyerLinkKeys: keys,
                                           buyerAccountWeeks: weeks, gainsRate: rate, today: today, rules: e.state.worldRules) {
        case .refused(let r): return .refused(r.message)
        case .ok(let q):
            guard Payments.liquid(e.state) >= q.buyerPays else { return .refused("You do not have that much in cash.") }
            let words: String = String(format: "%@ paid for %.1f%%, including %@ transfer tax. They are locked for %d game weeks.", cur.tidyShort(q.buyerPays), o.percent,
                                       cur.tidyShort(q.transferTax), CrowdStartupRules.lockWeeks)
            if let s = server {
                return await run {
                    let spec = WriteSpec(op: "buy_startup_offer", args: ["p_offer": o.id], label: "Buy shares in \(st.name)", scope: "offer:\(o.id)",
                                         needsLiveLink: true, once: true, expiresAt: nil)
                    let result: WriteResult = await OnlineActions.shared.perform(spec) { (key: String) -> Bool in
                        try await s.buy(o, currency: cur.country.currencyCode, today: today, key: key)
                    }
                    switch result {
                    case .rolledBack(let why): return .refused(why)
                    case .pending, .done:
                        await settle(store, online)
                        return .done(words)
                    }
                }
            }
            var out: Result<(CrowdStartupRules.SaleQuote, CrowdHolding), CrowdStartups.SaleFailure>?
            _ = store.act { (eng: inout GameEngine) -> Bool in
                eng.update { s, _, _ in out = CrowdStartups.buy(&s, startup: st, from: o.holding, percent: o.percent, price: o.price, accountWeeks: weeks, linkKeys: keys, gainsRate: rate, today: today) }
                return true
            }
            switch out {
            case .success(let r)?:
                device?.commitPurchase(offerID: o.id, startup: st, holding: r.1)
                return .done(words)
            case .failure(let f)?: return .refused(f.message)
            case nil: return .refused("The game is not ready.")
            }
        }
    }

    /// Sells shares near their value. On the device a buyer takes them at once; on the server they are offered and paid for when a buyer takes them.
    func sell(_ store: GameStore, online: OnlineSession?, startupID: String, percent: Double, price: Double) async -> StartupMarketResult {
        guard let e = store.engine, let st = service.startup(startupID),
              var mine = service.myHoldings().first(where: { (h: CrowdHolding) -> Bool in h.startupID == startupID }) else { return .refused("You hold no shares here.") }
        let cur: Currency = e.homeCurrency
        let today: Int = Self.today(e)
        if let s = server {
            let band = CrowdStartupRules.band(st, percent: percent, rules: e.state.worldRules)
            if today < mine.lockedUntil() { return .refused(CrowdStartupRules.SaleRefusal.locked(untilDay: mine.lockedUntil()).message) }
            guard price >= band.low - 0.005, price <= band.high + 0.005 else { return .refused(CrowdStartupRules.SaleRefusal.outsideBand(low: band.low, high: band.high).message) }
            return await run {
                do {
                    try await s.offer(st, percent: percent, price: price, today: today)
                    return .done("\(String(format: "%.1f%%", percent)) of \(st.name) is on offer for \(cur.tidyShort(price)). You are paid, less tax on any gain, when a buyer takes it.")
                } catch { return .refused(OnlineWords.friendly(error)) }
            }
        }
        guard let b = device?.buyer(startupID: st.id) else { return .refused("Nobody is buying shares in this startup now.") }
        let rate: Double = gainsRate(e)
        var out: Result<CrowdStartupRules.SaleQuote, CrowdStartups.SaleFailure>?
        _ = store.act { (eng: inout GameEngine) -> Bool in
            eng.update { s, _, _ in
                out = CrowdStartups.sell(&s, startup: st, holding: &mine, percent: percent, price: price, buyerID: b.id, buyerLinkKeys: [b.linkKey], buyerAccountWeeks: b.accountWeeks, gainsRate: rate, today: today)
            }
            return true
        }
        switch out {
        case .success(let r)?:
            device?.commitSale(startupID: st.id, remaining: mine)
            return .done("You received \(cur.tidyShort(r.sellerReceives)) after \(cur.tidyShort(r.gainsTax)) tax on the gain.")
        case .failure(let f)?: return .refused(f.message)
        case nil: return .refused("The game is not ready.")
        }
    }

    func cancelOffer(_ store: GameStore, startupID: String) async -> StartupMarketResult {
        guard let s = server else { return .refused("Nothing is on offer.") }
        return await run {
            do {
                try await s.cancelOffers(startupID: startupID)
                return .done("Your shares are no longer on offer.")
            } catch { return .refused(OnlineWords.friendly(error)) }
        }
    }

    /// Shares other players offer in one startup; on the server they are read when its page opens.
    func loadOffers(startupID: String) async {
        await server?.loadOffers(startupID: startupID)
    }

    /// The part of the player's own holding already on offer, on the server.
    func offered(startupID: String) -> Double { server?.offered(startupID: startupID) ?? 0 }

    /// A buyer for the player's shares on the device market.
    func deviceBuyer(startupID: String) -> StartupBuyer? { server == nil ? device?.buyer(startupID: startupID) : nil }
}
