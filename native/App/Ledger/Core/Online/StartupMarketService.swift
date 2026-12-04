import Businesses
import Countries
import Events
import Finance
import Foundation
import GameCore
import OnlineLogic
import Simulation
import SwiftUI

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

enum StartupMarketEvent: Equatable {
    case milestone(startupID: String, name: String, stage: Int, mine: Bool)
    case failed(startupID: String, name: String, mine: Bool, refunded: Double)
}

protocol StartupMarketService: AnyObject {
    var onChange: (() -> Void)? { get set }
    var myLinkKeys: Set<String> { get }

    func startups() -> [CrowdStartup]
    func startup(_ id: String) -> CrowdStartup?
    func myHoldings() -> [CrowdHolding]
    func offers(startupID: String) -> [StartupShareOffer]

    func advance() -> [StartupMarketEvent]
}

enum StartupMarketResult: Equatable {
    case done(String)
    case refused(String)
}

final class OfflineStartupMarketService: StartupMarketService {
    var onChange: (() -> Void)?
    let myLinkKeys: Set<String> = [CrowdStartups.me]

    func startups() -> [CrowdStartup] { [] }
    func startup(_ id: String) -> CrowdStartup? { nil }
    func myHoldings() -> [CrowdHolding] { [] }
    func offers(startupID: String) -> [StartupShareOffer] { [] }
    func advance() -> [StartupMarketEvent] { [] }
}

@MainActor
final class StartupMarketStore: ObservableObject {
    static let shared = StartupMarketStore()

    @Published private(set) var revision = 0
    @Published private(set) var busy = false
    var service: StartupMarketService {
        didSet { service.onChange = { [weak self] in self?.touch() }; touch() }
    }

    static func makeService() -> StartupMarketService {
        if let server = OnlineBackend.shared as? SupabaseOnlineService { return SupabaseStartupMarketService(online: server) }
        return OfflineStartupMarketService()
    }

    init(service: StartupMarketService? = nil) {
        let service = service ?? StartupMarketStore.makeService()
        self.service = service
        service.onChange = { [weak self] in self?.touch() }
    }

    private func touch() { DispatchQueue.main.async { [weak self] in self?.revision += 1 } }

    var server: SupabaseStartupMarketService? { (service as? SupabaseStartupMarketService).flatMap { (s: SupabaseStartupMarketService) -> SupabaseStartupMarketService? in s.live ? s : nil } }
    func accountWeeks(_ e: GameEngine) -> Int { server?.accountWeeks ?? e.state.week }
    static func today(_ e: GameEngine) -> Int { e.state.week * 7 + e.state.day }

    func gainsRate(_ e: GameEngine) -> Double { ServerWorldRates.gainsTax ?? e.context.homeCountry(e.state).capitalGainsTax }

    static func isMine(_ s: CrowdStartup) -> Bool { s.founderID == CrowdStartups.me }

    func listing(companyID: Int) -> CrowdStartup? {
        service.startups().first { (s: CrowdStartup) -> Bool in s.companyID == companyID && Self.isMine(s) && (s.status == .raising || s.status == .live) }
    }

    func sync(_ store: GameStore) {
        guard let s = service as? SupabaseStartupMarketService else { return }
        Task { @MainActor in await syncServer(store, s) }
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
        for ev in s.advance() { tell(store, ev, now.homeCurrency) }
    }

    private func tell(_ store: GameStore, _ ev: StartupMarketEvent, _ cur: Currency) {
        switch ev {
        case .milestone(_, let name, let stage, let mine):
            if !mine { store.tell("\(name): \(CrowdStartupRules.milestoneNames[stage].lowercased())", "The money held in escrow for this stage went to the founder.", tone: "good") }
        case .failed(_, let name, let mine, let refunded):
            if !mine { store.tell("\(name) has failed", refunded > 0 ? "\(cur.short(refunded)) still in escrow comes back to you. What was already released is lost, and your shares are worth nothing." : "Your shares are worth nothing.", tone: "bad") }
        }
    }

    private func run(_ body: () async -> StartupMarketResult) async -> StartupMarketResult {
        busy = true
        defer { busy = false }
        return await body()
    }

    private func settle(_ store: GameStore, _ online: OnlineSession?) async {
        await online?.syncWorld(store: store)
    }

    static let signInWords = "Startups need a signed-in account and a connection."

    func found(_ store: GameStore, online: OnlineSession?, sector: String, product: String, model: String, who: String, seed: Double, planFactor: Double, pitch: String) async -> StartupMarketResult {
        guard let e = store.engine else { return .refused("The game is not ready.") }
        guard server != nil else { return .refused(Self.signInWords) }
        let weeks: Int = accountWeeks(e), today: Int = Self.today(e)
        let text: String = String(pitch.trimmingCharacters(in: .whitespacesAndNewlines).prefix(CrowdStartupRules.pitchLimit))
        var out: CrowdStartups.FoundOutcome?
        _ = store.act { (eng: inout GameEngine) -> Bool in
            eng.update { s, d, c in
                out = CrowdStartups.found(&s, name: nil, sector: sector, product: product, model: model, who: who, seedMultiple: seed, planFactor: planFactor,
                                          pitch: text, accountWeeks: weeks, level: PlayerLevel.info(s).level, today: today, payEntry: false, data: d, context: c)
            }
            return true
        }
        switch out {
        case .ok(let st)?: return await list(store, online: online, st)
        case .refused(let why)?: return .refused(why)
        case nil: return .refused("The game is not ready.")
        }
    }

    func list(_ store: GameStore, online: OnlineSession?, _ st: CrowdStartup) async -> StartupMarketResult {
        guard let s = server, let e = store.engine else { return .refused(Self.signInWords) }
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

    func open(_ store: GameStore, online: OnlineSession?, companyID: Int, planFactor: Double, pitch: String) async -> StartupMarketResult {
        guard let e = store.engine, let f = Startups.founded(e.state, id: companyID), f.live else { return .refused("That startup is no longer running.") }
        guard server != nil else { return .refused(Self.signInWords) }
        let plan = CrowdStartupRules.Plan(cost: max(1, f.invested) * planFactor, founderPutIn: max(1, f.invested))
        guard plan.valid else { return .refused("That plan is not allowed: you put in at least a third of it yourself.") }
        let gate = CrowdStartupRules.foundGate(accountWeeks: accountWeeks(e), level: PlayerLevel.info(e.state).level)
        if !gate.allowed { return .refused(gate.reasons.joined(separator: " ")) }
        let st = CrowdStartup(id: "S\(companyID)", name: f.name, trade: f.sectorName, pitch: String(pitch.prefix(CrowdStartupRules.pitchLimit)), founderID: CrowdStartups.me,
                              founderName: "You", founderLinkKey: CrowdStartups.me, founderExits: e.founderRecord.exits, founderFails: e.founderRecord.fails,
                              plan: plan, createdDay: Self.today(e), companyID: companyID)
        return await list(store, online: online, st)
    }

    static func entryCost(_ e: GameEngine, plan: CrowdStartupRules.Plan) -> Double {
        max(e.homeCurrency.scaledPrice(CrowdStartupRules.entryCostReference), plan.cost * CrowdStartupRules.entryCostPlanShare).rounded()
    }

    func invest(_ store: GameStore, online: OnlineSession?, startupID: String, amount: Double) async -> StartupMarketResult {
        guard let s = server else { return .refused(Self.signInWords) }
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
                                   cur.short(amt), q.percent, q.releasedAtMilestone.lowercased(), CrowdStartupRules.lockWeeks)
        return await run {
            switch await s.invest(st, amount: amt, currency: cur.country.currencyCode, today: today) {
            case .rolledBack(let voice): return .refused(voice.text)
            case .pending, .done:
                await settle(store, online)
                return .done(words)
            }
        }
    }

    func buy(_ store: GameStore, online: OnlineSession?, offer o: StartupShareOffer) async -> StartupMarketResult {
        guard let s = server else { return .refused(Self.signInWords) }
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
            let words: String = String(format: "%@ paid for %.1f%%, including %@ transfer tax. They are locked for %d game weeks.", cur.short(q.buyerPays), o.percent,
                                       cur.short(q.transferTax), CrowdStartupRules.lockWeeks)
            return await run {
                switch await s.buy(o, currency: cur.country.currencyCode, today: today) {
                case .rolledBack(let voice): return .refused(voice.text)
                case .pending, .done:
                    await settle(store, online)
                    return .done(words)
                }
            }
        }
    }

    func sell(_ store: GameStore, online: OnlineSession?, startupID: String, percent: Double, price: Double) async -> StartupMarketResult {
        guard let s = server else { return .refused(Self.signInWords) }
        guard let e = store.engine, let st = service.startup(startupID),
              let mine = service.myHoldings().first(where: { (h: CrowdHolding) -> Bool in h.startupID == startupID }) else { return .refused("You hold no shares here.") }
        let cur: Currency = e.homeCurrency
        let today: Int = Self.today(e)
        let band = CrowdStartupRules.band(st, percent: percent, rules: e.state.worldRules)
        if today < mine.lockedUntil() { return .refused(CrowdStartupRules.SaleRefusal.locked(untilDay: mine.lockedUntil()).message) }
        guard price >= band.low - 0.005, price <= band.high + 0.005 else { return .refused(CrowdStartupRules.SaleRefusal.outsideBand(low: band.low, high: band.high).message) }
        return await run {
            do {
                try await s.offer(st, percent: percent, price: price, today: today)
                return .done("\(NumberStyle.home.percentPoints(percent, decimals: 1)) of \(st.name) is on offer for \(cur.short(price)). You are paid, less tax on any gain, when a buyer takes it.")
            } catch { return .refused(OnlineWords.friendly(error)) }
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

    func loadOffers(startupID: String) async {
        await server?.loadOffers(startupID: startupID)
    }

    func offered(startupID: String) -> Double { server?.offered(startupID: startupID) ?? 0 }
}
