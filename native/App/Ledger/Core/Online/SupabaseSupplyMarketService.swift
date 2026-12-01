import Foundation
import GameCore
import Businesses
import Simulation

// Supply between players through the server: every supplier is a player's company, and the player's own companies are
// offered there for the lines their trades produce. Until the server has answered, and for deals made on the device
// market, the device market answers instead, with the same shapes; a signed-in player never sees device listings.
final class SupabaseSupplyMarketService: SupplyMarketService, @unchecked Sendable {
    var onChange: (() -> Void)?

    private let online: SupabaseOnlineService
    private let device: MockSupplyMarketService
    private let lock = NSLock()

    private var live = false
    private var signedIn = false
    private var me = ""
    private var rows: [SupplyListing] = []
    private var currencyOf: [String: String] = [:]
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

    init(online: SupabaseOnlineService, device: MockSupplyMarketService = MockSupplyMarketService()) {
        self.online = online
        self.device = device
        device.onChange = { [weak self] in self?.onChange?() }
    }

    var ownerID: String {
        let mine: String? = lock.withLock { () -> String? in live && !me.isEmpty ? me : nil }
        return mine ?? (serverAuthoritative ? "" : device.ownerID)
    }

    // MARK: Reading

    func listings(lineID: String) -> [SupplyListing] {
        let found: [SupplyListing]? = lock.withLock { () -> [SupplyListing]? in
            live ? rows.filter { (l: SupplyListing) -> Bool in l.lineID == lineID && !l.stopped } : nil
        }
        guard let list = found else { return serverAuthoritative ? [] : device.listings(lineID: lineID) }
        return SupabaseSupply.ordered(list)
    }

    func listing(_ id: String) -> SupplyListing? {
        let found: SupplyListing? = lock.withLock { () -> SupplyListing? in rows.first { (l: SupplyListing) -> Bool in l.id == id } }
        return found ?? (serverAuthoritative ? nil : device.listing(id))
    }

    func profile(ownerID: String) -> SupplierProfile? {
        let found: SupplierProfile? = lock.withLock { () -> SupplierProfile? in
            guard live, let first = rows.first(where: { (l: SupplyListing) -> Bool in l.ownerID == ownerID }) else { return nil }
            let theirs: [SupplyListing] = rows.filter { (l: SupplyListing) -> Bool in l.ownerID == ownerID && !l.stopped }
            return SupplierProfile(ownerID: ownerID, ownerName: first.ownerName, profileCode: first.profileCode, isFriend: first.isFriend, listings: theirs)
        }
        return found ?? (serverAuthoritative ? nil : device.profile(ownerID: ownerID))
    }

    func knownSuppliers() -> Set<String> { device.knownSuppliers() }

    func setKnown(ownerID: String, _ known: Bool) { device.setKnown(ownerID: ownerID, known) }

    func contract(buyerCompanyID: Int, lineID: String) -> SupplyContract? {
        lock.withLock { () -> SupplyContract? in
            contracts.first { (c: SupplyContract) -> Bool in c.buyerCompanyID == buyerCompanyID && c.lineID == lineID }
        }
    }

    func randomPick(lineID: String, units: Int, today: Int, seed: String, excluding: Set<String>) -> SupplyListing? {
        SupplyChoice.draw(SupplyChoice.randomPool(listings(lineID: lineID), units: units, buyerLinkKeys: buyerLinkKeys, today: today), seed: seed, excluding: excluding)
    }

    func wellKnown(lineID: String, units: Int, today: Int) -> [SupplyListing] {
        SupplyChoice.wellKnown(listings(lineID: lineID), units: units, buyerLinkKeys: buyerLinkKeys, today: today)
    }

    func openContractsAsSupplier(ownerID: String) -> Int {
        let mine: Int? = lock.withLock { () -> Int? in live && SupabaseSupply.same(ownerID, me) ? buyersOfMine : nil }
        return mine ?? (serverAuthoritative ? 0 : device.openContractsAsSupplier(ownerID: ownerID))
    }

    func demandPosts(today: Int) -> [DemandPost] { device.demandPosts(today: today) }

    // MARK: Deals

    // The deal counts at once on the device and is sent to the server straight after; if the server refuses it, the buyer is told and the line falls back.
    func sign(buyerCompanyID: Int, lineID: String, listingID: String, unitsPerWeek: Int, today: Int) -> SupplySignResult {
        let previous: SupplyContract? = contract(buyerCompanyID: buyerCompanyID, lineID: lineID)
        guard SupabaseSupply.isServerListing(listingID) else {
            let r: SupplySignResult = device.sign(buyerCompanyID: buyerCompanyID, lineID: lineID, listingID: listingID, unitsPerWeek: unitsPerWeek, today: today)
            if case .signed(let c) = r {
                lock.withLock {
                    release(buyerCompanyID: buyerCompanyID, lineID: lineID)
                    contracts.append(c)
                }
                kick(now: true)
            }
            return r
        }
        let keys: Set<String> = buyerLinkKeys
        let r: SupplySignResult = lock.withLock { () -> SupplySignResult in
            guard let i = rows.firstIndex(where: { (l: SupplyListing) -> Bool in l.id == listingID }) else { return .refused("That offer is gone.") }
            let l: SupplyListing = rows[i]
            let held: Int = previous?.listingID == listingID ? (previous?.unitsPerWeek ?? 0) : 0
            if held == 0, let m = SupplyGuards.availability(l, buyerLinkKeys: keys, units: unitsPerWeek, today: today).message { return .refused(m) }
            let room: Int = SupplyGuards.effectiveCapacity(l) - l.committedUnits + held
            guard unitsPerWeek <= room else { return .refused("They can take \(max(0, room)) more units a week for now.") }
            release(buyerCompanyID: buyerCompanyID, lineID: lineID)
            let c = SupplyContract(id: "S-" + UUID().uuidString, buyerCompanyID: buyerCompanyID, lineID: lineID, listingID: listingID, supplierOwnerID: l.ownerID,
                                   supplierName: l.ownerName, unitsPerWeek: unitsPerWeek, startDay: today)
            contracts.append(c)
            if let j = rows.firstIndex(where: { (x: SupplyListing) -> Bool in x.id == listingID }) { rows[j].committedUnits += unitsPerWeek }
            return .signed(c)
        }
        guard case .signed = r else { return r }
        if let previous, !SupabaseSupply.isServerListing(previous.listingID) { device.endContract(buyerCompanyID: buyerCompanyID, lineID: lineID) }
        onChange?()
        kick(now: true)
        return r
    }

    // Drops the deal of a company on a line and gives the room back. The caller holds the lock.
    private func release(buyerCompanyID: Int, lineID: String) {
        guard let k = contracts.firstIndex(where: { (c: SupplyContract) -> Bool in c.buyerCompanyID == buyerCompanyID && c.lineID == lineID }) else { return }
        let c: SupplyContract = contracts.remove(at: k)
        if let j = rows.firstIndex(where: { (l: SupplyListing) -> Bool in l.id == c.listingID }) {
            rows[j].committedUnits = max(0, rows[j].committedUnits - c.unitsPerWeek)
        }
    }

    func endContract(buyerCompanyID: Int, lineID: String) {
        guard let gone = contract(buyerCompanyID: buyerCompanyID, lineID: lineID) else { return }
        lock.withLock { release(buyerCompanyID: buyerCompanyID, lineID: lineID) }
        if SupabaseSupply.isServerListing(gone.listingID) {
            kick(now: true)
        } else {
            device.endContract(buyerCompanyID: buyerCompanyID, lineID: lineID)
        }
        onChange?()
    }

    func reserve(listingID: String, units: Int, today: Int) -> String? {
        guard SupabaseSupply.isServerListing(listingID) else { return device.reserve(listingID: listingID, units: units, today: today) }
        let keys: Set<String> = buyerLinkKeys
        return lock.withLock { () -> String? in
            guard let l = rows.first(where: { (x: SupplyListing) -> Bool in x.id == listingID }) else { return "That offer is gone." }
            if let m = SupplyGuards.availability(l, buyerLinkKeys: keys, units: units, today: today).message { return m }
            let room: Int = SupplyGuards.effectiveCapacity(l) - l.committedUnits
            return units <= room ? nil : "They can take \(max(0, room)) more units this week."
        }
    }

    // Deals the game no longer has are dropped here too, so the server stops them.
    func keep(only ids: Set<String>) {
        let gone: [SupplyContract] = lock.withLock { () -> [SupplyContract] in
            guard restored else { return [] }
            let out: [SupplyContract] = contracts.filter { (c: SupplyContract) -> Bool in !ids.contains(c.id) }
            for c in out { release(buyerCompanyID: c.buyerCompanyID, lineID: c.lineID) }
            return out
        }
        guard !gone.isEmpty else { return }
        for c in gone where !SupabaseSupply.isServerListing(c.listingID) { device.endContract(buyerCompanyID: c.buyerCompanyID, lineID: c.lineID) }
        onChange?()
        kick(now: true)
    }

    func restore(contracts saved: [SupplyContract]) {
        lock.withLock {
            contracts = saved
            restored = true
            processedWeek = nil
            ended = []
        }
        device.restore(contracts: saved.filter { (c: SupplyContract) -> Bool in !SupabaseSupply.isServerListing(c.listingID) })
        onChange?()
        kick(now: true)
    }

    // MARK: Weeks

    func advance(today: Int) -> [SupplyMarketEvent] {
        let fromDevice: [SupplyMarketEvent] = device.advance(today: today)
        let week: Int = today / 7
        let fromServer: [SupplyMarketEvent] = lock.withLock { () -> [SupplyMarketEvent] in
            for ev in fromDevice {
                if case .supplierEnded(let f) = ev { contracts.removeAll { (c: SupplyContract) -> Bool in c.id == f.contract.id } }
            }
            var out: [SupplyMarketEvent] = ended.map { (f: SupplyFallback) -> SupplyMarketEvent in SupplyMarketEvent.supplierEnded(f) }
            ended = []
            guard let last = processedWeek else { processedWeek = week; return out }
            guard week > last else { return out }
            // Each game week the supplier delivers what its record says it delivers; the money to a real supplier moves on the server.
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
        return fromDevice + fromServer
    }

    func supplierStopped(ownerID: String, reason: SupplyEnd) -> [SupplyFallback] {
        let (mine, fromServer): (Bool, [SupplyFallback]) = lock.withLock { () -> (Bool, [SupplyFallback]) in
            let r = SupplyContracts.end(contracts, supplierOwnerID: ownerID, reason: reason)
            contracts = r.kept
            return (SupabaseSupply.same(ownerID, me), r.fallbacks)
        }
        let fromDevice: [SupplyFallback] = device.supplierStopped(ownerID: mine ? device.ownerID : ownerID, reason: reason)
        let known: Set<String> = Set(fromServer.map { (f: SupplyFallback) -> String in f.contract.id })
        onChange?()
        return fromServer + fromDevice.filter { (f: SupplyFallback) -> Bool in !known.contains(f.contract.id) }
    }

    // MARK: Server

    // What the player's companies offer and the currencies they buy in, as the game works them out each time it looks.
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
        // A short wait lets a deal that the game refuses to book be taken back before anything is sent.
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 400_000_000)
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

    // One round with the server: own offers up, the market and the deals down, then both sides are made to agree.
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
            let mapped: [SupplyListing] = market.listings.map { (r: SupplyListingRow) -> SupplyListing in
                SupabaseSupply.listing(r, me: uid, tradeNames: Self.tradeNames)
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

    // The whole set goes up when it is new or a company or line came or went; a changed size waits ten minutes.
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

    // The device's deals lead: one the server lacks is signed there, one the server ended is ended here with its reason,
    // and one the server still runs that the game no longer has is ended there.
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
            if onServer { continue }
            guard let currency = lock.withLock({ currencyOf[c.listingID] }) else {
                drop(c, reason: .stopped)
                continue
            }
            do {
                let params: [String: Any] = ["p_company_key": key, "p_line_id": c.lineID, "p_listing": c.listingID, "p_units": c.unitsPerWeek, "p_currency": currency]
                _ = try await online.rpcData("sign_supply_contract", params)
            } catch {
                guard refused(error) else { throw error }
                drop(c, reason: .expired)
            }
        }
        let kept: [SupplyContract] = lock.withLock { contracts }
        for a in deals.active {
            let wantedHere: Bool = kept.contains { (c: SupplyContract) -> Bool in SupabaseSupply.companyKey(c.buyerCompanyID) == a.buyerCompanyKey && c.lineID == a.lineID }
            if wantedHere { continue }
            let params: [String: Any] = ["p_company_key": a.buyerCompanyKey, "p_line_id": a.lineID]
            do { _ = try await online.rpcData("end_supply_contract", params) } catch { guard refused(error) else { throw error } }
        }
    }

    // A deal the server will not run ends on the device too, and the buyer is told in the next round of events.
    private func drop(_ c: SupplyContract, reason: SupplyEnd) {
        lock.withLock {
            guard contracts.contains(where: { (x: SupplyContract) -> Bool in x.id == c.id }) else { return }
            release(buyerCompanyID: c.buyerCompanyID, lineID: c.lineID)
            if let told = SupabaseSupply.fallback(c, reason: reason) { ended.append(told) }
        }
    }
}
