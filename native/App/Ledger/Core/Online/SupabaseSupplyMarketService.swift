import Businesses
import Foundation
import GameCore
import OnlineLogic
import Simulation

final class SupabaseSupplyMarketService: SupplyMarketService, @unchecked Sendable {
    var onChange: (() -> Void)?

    private let online: SupabaseOnlineService
    private let lock = NSLock()
    private static let knownKey = "supplyMarket.known"
    private var knownIDs: Set<String> = Set(UserDefaults.standard.stringArray(forKey: SupabaseSupplyMarketService.knownKey) ?? [])

    private var live = false
    private var signedIn = false
    private var me = ""
    private var rows: [SupplyListing] = []
    private var currencyOf: [String: String] = [:]
    private var marketPrices: [String: Double] = [:]
    private var activeDeals: [SupplyContractRow] = []
    private var toEnd: Set<String> = []
    private var contracts: [SupplyContract] = []
    private var restored = false
    private var ended: [SupplyFallback] = []
    private var buyersOfMine = 0
    private var processedWeek: Int?
    private var wanted: (offers: [OwnSupplyOffer], currencies: [String])?
    private var sentOffers: [OwnSupplyOffer]?
    private var offersNextAt: Date = .distantPast
    private var lastSync: Date = .distantPast
    private var running = false
    private var dirty = false

    var serverAuthoritative: Bool { lock.withLock { signedIn } }

    let buyerLinkKeys: Set<String> = [SupabaseSupply.ownLinkKey]

    private static let tradeNames: [String: String] = {
        guard let c = try? TradeCatalog.bundled() else { return [:] }
        return c.trades.mapValues { (t: Trade) -> String in t.name }
    }()

    init(online: SupabaseOnlineService) {
        self.online = online
    }

    var ownerID: String {
        lock.withLock { () -> String in live ? me : "" }
    }

    func listings(lineID: String) -> [SupplyListing] {
        let found: [SupplyListing]? = lock.withLock { () -> [SupplyListing]? in
            live ? rows.filter { (l: SupplyListing) -> Bool in l.lineID == lineID && !l.stopped } : nil
        }
        guard let list = found else { return [] }
        return SupabaseSupply.ordered(list)
    }

    func listing(_ id: String) -> SupplyListing? {
        lock.withLock { () -> SupplyListing? in rows.first { (l: SupplyListing) -> Bool in l.id == id } }
    }

    func profile(ownerID: String) -> SupplierProfile? {
        lock.withLock { () -> SupplierProfile? in
            guard live, let first = rows.first(where: { (l: SupplyListing) -> Bool in l.ownerID == ownerID }) else { return nil }
            let theirs: [SupplyListing] = rows.filter { (l: SupplyListing) -> Bool in l.ownerID == ownerID && !l.stopped }
            return SupplierProfile(ownerID: ownerID, ownerName: first.ownerName, profileCode: first.profileCode, isFriend: first.isFriend, listings: theirs)
        }
    }

    func knownSuppliers() -> Set<String> { lock.withLock { knownIDs } }

    func setKnown(ownerID: String, _ known: Bool) {
        let saved: [String] = lock.withLock { () -> [String] in
            if known { knownIDs.insert(ownerID) } else { knownIDs.remove(ownerID) }
            return Array(knownIDs)
        }
        UserDefaults.standard.set(saved, forKey: Self.knownKey)
    }

    func contract(buyerCompanyID: Int, lineID: String) -> SupplyContract? {
        lock.withLock { () -> SupplyContract? in
            contracts.first { (c: SupplyContract) -> Bool in c.buyerCompanyID == buyerCompanyID && c.lineID == lineID }
        }
    }

    func openContractsAsSupplier(ownerID: String) -> Int {
        lock.withLock { () -> Int in live && SupabaseSupply.same(ownerID, me) ? buyersOfMine : 0 }
    }


    func marketPrice(currency: String) -> Double? { lock.withLock { marketPrices[currency] } }

    func sendOffer(_ draft: SupplyOfferDraft, today: Int) async throws -> String {
        guard serverAuthoritative else { throw OnlineError.notSignedIn }
        guard let l = listing(draft.listingID), SupabaseSupply.isServerListing(l.id) else { throw OnlineError.notFound }
        let currency: String? = lock.withLock { currencyOf[l.id] }
        guard let currency, let base = marketPrice(currency: currency) else { throw OnlineError.busy }
        let params: [String: Any] = [
            "p_kind": "supply", "p_seller": l.ownerID, "p_seller_key": l.companyKey, "p_buyer_key": SupabaseSupply.companyKey(draft.buyerCompanyID), "p_product": draft.lineID,
            "p_quantity": draft.units, "p_price": (base * draft.unitFactor * 100).rounded() / 100, "p_units": 0, "p_discount": 0, "p_weeks": draft.weeks, "p_pay": 0,
            "p_reliability": 0.8, "p_share": 0, "p_trade": "",
        ]
        let data: Data = try await online.rpcData("send_desk_request", params)
        return try await online.decode(String.self, data)
    }

    func answerCounter(offerID: String, accept: Bool) async throws -> Bool {
        guard SupabaseSupply.isServerListing(offerID) else { throw OnlineError.notFound }
        let data: Data = try await online.rpcData("accept_desk_counter", ["p_request": offerID, "p_accept": accept])
        kick(now: true)
        let status: String = (try? await online.decode(DeskAnswerRow.self, data))?.status ?? ""
        return !accept || status == "accepted"
    }

    func postWant(_ draft: SupplyWantDraft, currency: String) async throws {
        guard let base = marketPrice(currency: currency) else { throw OnlineError.busy }
        let params: [String: Any] = ["p_buyer_key": SupabaseSupply.companyKey(draft.buyerCompanyID), "p_line": draft.lineID, "p_currency": currency, "p_units": draft.units,
                                     "p_price": (base * draft.unitFactor * 100).rounded() / 100, "p_weeks": draft.weeks]
        _ = try await online.rpcData("post_supply_want", params)
    }

    func withdrawWant(buyerCompanyID: Int, lineID: String) async throws {
        _ = try await online.rpcData("withdraw_supply_want", ["p_buyer_key": SupabaseSupply.companyKey(buyerCompanyID), "p_line": lineID])
    }

    func newContracts(today: Int) -> [SupplyContract] {
        lock.withLock { () -> [SupplyContract] in
            guard restored else { return [] }
            var out: [SupplyContract] = []
            for a in activeDeals {
                guard let id = OnlineSettlements.companyID(fromKey: a.buyerCompanyKey), let l = rows.first(where: { (x: SupplyListing) -> Bool in SupabaseSupply.same(x.id, a.listingID) }) else { continue }
                let known: Bool = contracts.contains { (c: SupplyContract) -> Bool in c.buyerCompanyID == id && c.lineID == a.lineID && SupabaseSupply.same(c.listingID, a.listingID) }
                if known || toEnd.contains(Self.dealKey(a)) { continue }
                let start: Date = a.signedAt ?? Date()
                let weeks: Int = a.endsAt.map { (end: Date) -> Int in max(1, Int((end.timeIntervalSince(start) / 604_800).rounded())) } ?? 0
                let day: Int = today
                let c = SupplyContract(id: a.id, buyerCompanyID: id, lineID: a.lineID, listingID: l.id, supplierOwnerID: a.supplierOwnerID, supplierName: a.supplierName,
                                       unitsPerWeek: a.unitsPerWeek, startDay: day, unitFactor: SupabaseSupply.factor(price: a.unitPrice, currency: currencyOf[l.id] ?? "", market: marketPrices),
                                       endDay: weeks > 0 ? day + weeks * 7 : nil)
                contracts.append(c)
                if let j = rows.firstIndex(where: { (x: SupplyListing) -> Bool in x.id == l.id }) { rows[j].committedUnits += a.unitsPerWeek }
                out.append(c)
            }
            return out
        }
    }

    private static func dealKey(_ a: SupplyContractRow) -> String { a.buyerCompanyKey + "|" + a.lineID + "|" + a.listingID.lowercased() }

    private func release(buyerCompanyID: Int, lineID: String) {
        guard let k = contracts.firstIndex(where: { (c: SupplyContract) -> Bool in c.buyerCompanyID == buyerCompanyID && c.lineID == lineID }) else { return }
        let c: SupplyContract = contracts.remove(at: k)
        toEnd.insert(SupabaseSupply.companyKey(c.buyerCompanyID) + "|" + c.lineID + "|" + c.listingID.lowercased())
        if let j = rows.firstIndex(where: { (l: SupplyListing) -> Bool in l.id == c.listingID }) {
            rows[j].committedUnits = max(0, rows[j].committedUnits - c.unitsPerWeek)
        }
    }

    func endContract(buyerCompanyID: Int, lineID: String) {
        guard let gone = contract(buyerCompanyID: buyerCompanyID, lineID: lineID) else { return }
        lock.withLock { release(buyerCompanyID: buyerCompanyID, lineID: lineID) }
        if SupabaseSupply.isServerListing(gone.listingID) { kick(now: true) }
        onChange?()
    }

    func keep(only ids: Set<String>) {
        let gone: [SupplyContract] = lock.withLock { () -> [SupplyContract] in
            guard restored else { return [] }
            let out: [SupplyContract] = contracts.filter { (c: SupplyContract) -> Bool in !ids.contains(c.id) }
            for c in out { release(buyerCompanyID: c.buyerCompanyID, lineID: c.lineID) }
            return out
        }
        guard !gone.isEmpty else { return }
        onChange?()
        kick(now: true)
    }

    func restore(contracts saved: [SupplyContract]) {
        lock.withLock {
            contracts = saved.filter { (c: SupplyContract) -> Bool in SupabaseSupply.isServerListing(c.listingID) }
            restored = true
            processedWeek = nil
            ended = saved.filter { (c: SupplyContract) -> Bool in !SupabaseSupply.isServerListing(c.listingID) }
                .compactMap { (c: SupplyContract) -> SupplyFallback? in SupabaseSupply.fallback(c, reason: .stopped) }
        }
        onChange?()
        kick(now: true)
    }

    func advance(today: Int) -> [SupplyMarketEvent] {
        let week: Int = today / 7
        return lock.withLock { () -> [SupplyMarketEvent] in
            var out: [SupplyMarketEvent] = ended.map { (f: SupplyFallback) -> SupplyMarketEvent in SupplyMarketEvent.supplierEnded(f) }
            ended = []
            guard let last = processedWeek else { processedWeek = week; return out }
            guard week > last else { return out }
            var units: [String: Int] = [:]
            for c in contracts where SupabaseSupply.isServerListing(c.listingID) { units[c.listingID, default: 0] += c.unitsPerWeek }
            for (listingID, n) in units.sorted(by: { (a: (key: String, value: Int), b: (key: String, value: Int)) -> Bool in a.key < b.key }) {
                let word: DeliveryWord? = rows.first { (l: SupplyListing) -> Bool in l.id == listingID }?.word
                for w in max(last + 1, week - 3)...week {
                    out.append(.delivery(listingID: listingID, promised: n, delivered: SupabaseSupply.delivered(of: n, word: word, key: "\(listingID):\(w)"), orders: 1, late: 0))
                }
            }
            processedWeek = week
            return out
        }
    }

    func supplierStopped(ownerID: String, reason: SupplyEnd) -> [SupplyFallback] {
        let fallbacks: [SupplyFallback] = lock.withLock { () -> [SupplyFallback] in
            let r = SupplyContracts.end(contracts, supplierOwnerID: ownerID, reason: reason)
            contracts = r.kept
            return r.fallbacks
        }
        onChange?()
        return fallbacks
    }

    func follow(offers: [OwnSupplyOffer], currencies: [String]) {
        let steady: [OwnSupplyOffer] = offers.map { (o: OwnSupplyOffer) -> OwnSupplyOffer in
            var x: OwnSupplyOffer = o
            x.capacity = SupabaseSupply.steady(o.capacity)
            return x
        }
        let changed: Bool = lock.withLock { () -> Bool in
            let was = wanted
            wanted = (steady, currencies)
            return was == nil || was?.currencies != currencies || SupabaseSupply.offerKeys(was?.offers ?? []) != SupabaseSupply.offerKeys(steady)
        }
        kick(now: changed)
    }

    private func kick(now: Bool) {
        let start: Bool = lock.withLock { () -> Bool in
            if now { dirty = true }
            guard !running, dirty || Date().timeIntervalSince(lastSync) > 45 else { return false }
            running = true
            return true
        }
        guard start else { return }
        Task { [weak self] in
            await self?.run()
        }
    }

    private func run() async {
        lock.withLock { dirty = false }
        let changed: Bool = await exchange()
        let again: Bool = lock.withLock { () -> Bool in
            running = false
            lastSync = Date()
            return dirty
        }
        if changed { onChange?() }
        if again { kick(now: true) }
    }

    private func signedOut(_ error: Error) -> Bool { (error as? OnlineError) == .notSignedIn }

    private func refused(_ error: Error) -> Bool {
        guard let e = error as? OnlineError else { return false }
        switch e {
        case .rejected, .notFound, .blocked: return true
        default: return false
        }
    }

    private func exchange() async -> Bool {
        guard let uid = await online.signedInUserID() else {
            lock.withLock { signedIn = false }
            return false
        }
        lock.withLock { signedIn = true }
        let asked: (offers: [OwnSupplyOffer], currencies: [String])? = lock.withLock { wanted }
        guard let plan = asked else { return false }
        do {
            try await sendOffers(plan.offers)
            let params: [String: Any] = ["p_currencies": Array(plan.currencies.prefix(8))]
            let marketData: Data = try await online.rpcData("supply_market", params)
            let market: SupplyMarketRow = try await online.decode(SupplyMarketRow.self, marketData)
            let prices: [String: Double] = market.marketPrices ?? [:]
            let mapped: [SupplyListing] = market.listings.map { (r: SupplyListingRow) -> SupplyListing in
                SupabaseSupply.listing(r, me: uid, tradeNames: Self.tradeNames, market: prices)
            }
            var currencies: [String: String] = [:]
            for r in market.listings { currencies[r.id] = r.currency }
            let dealData: Data = try await online.rpcData("my_supply_contracts")
            let deals: SupplyContractsRow = try await online.decode(SupplyContractsRow.self, dealData)
            lock.withLock {
                me = uid
                live = true
                rows = mapped
                currencyOf = currencies
                marketPrices = prices
                activeDeals = deals.active
                buyersOfMine = deals.asSupplier
            }
            try await settle(deals)
            return true
        } catch {
            if signedOut(error) {
                lock.withLock { live = false }
                return true
            }
            return false
        }
    }

    private func sendOffers(_ offers: [OwnSupplyOffer]) async throws {
        let due: Bool = lock.withLock { () -> Bool in
            guard let sent = sentOffers else { return true }
            if SupabaseSupply.offerKeys(sent) != SupabaseSupply.offerKeys(offers) { return true }
            return sent != offers && Date() >= offersNextAt
        }
        guard due else { return }
        do {
            let list: [[String: Any]] = offers.map { (o: OwnSupplyOffer) -> [String: Any] in SupabaseSupply.offerParams(o) }
            let params: [String: Any] = ["p_offers": list]
            _ = try await online.rpcData("sync_supply_offers", params)
        } catch {
            guard refused(error) else { throw error }
        }
        lock.withLock {
            sentOffers = offers
            offersNextAt = Date().addingTimeInterval(600)
        }
    }

    private func settle(_ deals: SupplyContractsRow) async throws {
        let ready: Bool = lock.withLock { restored }
        guard ready else { return }
        lock.withLock {
            for f in deals.fallbacks {
                guard let reason = SupabaseSupply.endReason(f.endReason),
                      let k = contracts.firstIndex(where: { (c: SupplyContract) -> Bool in
                          SupabaseSupply.companyKey(c.buyerCompanyID) == f.buyerCompanyKey && c.lineID == f.lineID && SupabaseSupply.same(c.listingID, f.listingID)
                      }) else { continue }
                if let told = SupabaseSupply.fallback(contracts.remove(at: k), reason: reason) { ended.append(told) }
            }
        }
        let local: [SupplyContract] = lock.withLock { contracts.filter { (c: SupplyContract) -> Bool in SupabaseSupply.isServerListing(c.listingID) } }
        for c in local {
            let key: String = SupabaseSupply.companyKey(c.buyerCompanyID)
            let onServer: Bool = deals.active.contains { (a: SupplyContractRow) -> Bool in
                a.buyerCompanyKey == key && a.lineID == c.lineID && SupabaseSupply.same(a.listingID, c.listingID)
            }
            if !onServer { drop(c, reason: .expired) }
        }
        let pending: Set<String> = lock.withLock { toEnd }
        for a in deals.active where pending.contains(Self.dealKey(a)) {
            let params: [String: Any] = ["p_company_key": a.buyerCompanyKey, "p_line_id": a.lineID]
            do { _ = try await online.rpcData("end_supply_contract", params) } catch { guard refused(error) else { throw error } }
        }
        lock.withLock { toEnd.subtract(pending) }
    }

    private func drop(_ c: SupplyContract, reason: SupplyEnd) {
        lock.withLock {
            guard contracts.contains(where: { (x: SupplyContract) -> Bool in x.id == c.id }) else { return }
            release(buyerCompanyID: c.buyerCompanyID, lineID: c.lineID)
            if let told = SupabaseSupply.fallback(c, reason: reason) { ended.append(told) }
        }
    }
}
