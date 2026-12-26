import Foundation
import GameCore
import OnlineLogic
import Observation
import Simulation

struct AuctionPurse {
    var cash: Int
    var priceLevel: Double
    var format: (Int) -> String
}

private struct OwedMissionGold: Codable, Equatable {
    var id: String
    var period: String
    var gold: Int
}

struct XRayScan: Equatable, Sendable {
    var kind: BoxKind
    var result: BoxResult
    var price: Int
}

@MainActor @Observable
final class StoreSession {
    static let shared = StoreSession()
    private static let viewAsFreeKey = "ledger.admin.viewAsFree"

    private(set) var state = StoreState()
    private(set) var auctions: AuctionsSnapshot?
    private(set) var loaded = false
    private(set) var server: ServerStoreInfo?
    private(set) var readOnly = false
    private(set) var viewAsFree = UserDefaults.standard.bool(forKey: StoreSession.viewAsFreeKey)
    var problem: String?
    private(set) var notes: [String] = []
    private(set) var pendingOpening: BoxOpening?
    private(set) var scans: [String: XRayScan] = [:]
    @ObservationIgnored private var opening = false

    @ObservationIgnored var moneyPrizeHandler: ((Int, String) -> Void)?
    @ObservationIgnored var moneyPackHandler: ((String, String) -> Double?)?
    @ObservationIgnored var purse: (() -> AuctionPurse?)?
    @ObservationIgnored var cashText: ((Int) -> String)?
    @ObservationIgnored var cashHandler: ((Int, String, String) -> Void)?
    @ObservationIgnored var holdHandler: ((Int) -> Void)?
    @ObservationIgnored var adminHandler: ((Bool) -> Void)?
    @ObservationIgnored var lootHandler: ((String) -> Void)?
    @ObservationIgnored var rewardHandler: ((AccountReward, @escaping (RewardGrant?) -> Void) -> Void)?
    @ObservationIgnored var grantHandler: ((ServerGiftReward) -> Void)?
    @ObservationIgnored var grantNoteHandler: ((String) -> Void)?
    @ObservationIgnored private let store: any StoreService
    @ObservationIgnored private let market: any AuctionService
    @ObservationIgnored private let remote: ServerStore?
    @ObservationIgnored private let vault: GoldVault
    @ObservationIgnored private var settledAccount: String?
    @ObservationIgnored var accountArrived: (() -> Void)?
    @ObservationIgnored private var levelAsked = 0
    @ObservationIgnored private var loading = false

    init() {
        let backend = StoreBackend.make()
        store = backend.store
        market = backend.auctions
        remote = backend.server
        vault = backend.vault
        TrustedClock.remember(lastServerTime: ServerStoreCache.lastServerTime)
        if remote != nil, let cached = ServerStoreCache.load() {
            state = cached.state
            server = cached.info
            readOnly = true
            applyPrices(cached.info)
        }
    }

    var isServerBacked: Bool { remote != nil }
    var canSpend: Bool { remote == nil || (!readOnly && server != nil) }

    var gold: Int { state.wallet.balance }
    var available: Int { state.wallet.available }
    var cash: Int { purse?()?.cash ?? 0 }
    var heldCash: Int { AuctionRules.held(by: GoldVault.meID, in: auctions?.auctions ?? []) }
    var lockedCash: Int { isServerBacked ? 0 : heldCash }
    var spendableCash: Int { max(0, cash - lockedCash) }
    var priceLevel: Double { purse?()?.priceLevel ?? 1 }
    func money(_ n: Int) -> String { purse?()?.format(n) ?? n.whole }

    func load() async {
        guard remote != nil else {
            state = await store.state()
            let refund: Int = SeasonModel.shared.refundRetired()
            if refund > 0 { state = await store.grant(boxes: [], gold: refund) }
            if ProcessInfo.processInfo.arguments.contains("-showcase-gold"), state.wallet.balance < 1_000 {
                state = await store.grant(boxes: [], gold: 2_000)
            }
            if TourWorld.enabled, !TourWorld.boxesSeeded {
                TourWorld.boxesSeeded = true
                state = await vault.setStock(TourWorld.boxes)
            }
            loaded = true
            return
        }
        guard !loading else { return }
        loading = true
        defer { loading = false }
        await refreshServer()
        loaded = true
    }

    func lookAnswer(quiet: Bool, _ call: (SupabaseOnlineService) async throws -> Data) async -> (Data?, String?) {
        guard let remote else { return (nil, offlineText) }
        if !canSpend { await refreshServer() }
        guard canSpend else { return (nil, offlineText) }
        do {
            let data: Data = try await call(remote.online)
            if let snap = try? remote.snapshot(data) { adopt(snap) }
            return (data, nil)
        } catch {
            return (nil, quiet ? nil : problemText(error))
        }
    }

    private func problemText(_ error: Error) -> String {
        if case OnlineError.rejected(let key) = error { return key.contains(" ") ? key : ConflictVoice.voice(serverKey: key, amount: "", context: .none).text }
        return (error as? LocalizedError)?.errorDescription ?? ConflictVoice.transport(.timedOut).text
    }

    private var offlineText: String { StoreError.offline.errorDescription ?? "You are offline." }

    private func refreshServer() async {
        guard let remote else { return }
        do {
            adopt(try await remote.state())
            await settleAccount()
            await announceGrants(remote)
        } catch {
            readOnly = true
        }
    }

    private func announceGrants(_ remote: ServerStore) async {
        guard let data = try? await remote.online.storeTakeGrants(), let notices = try? remote.body([ServerGrantNotice].self, data) else { return }
        for n in notices {
            let boxes: [String: Int] = n.box.map { (b: String) -> [String: Int] in [b: n.boxes] } ?? [:]
            if n.gold != 0 || n.item != nil || !boxes.isEmpty {
                grantHandler?(ServerGiftReward(gold: n.gold, items: n.item.map { (i: String) -> [String] in [i] } ?? [], boxes: boxes))
            }
            if let note = n.note, !note.isEmpty { grantNoteHandler?(note) }
        }
    }

    private func adopt(_ snap: ServerStoreSnapshot) {
        if let known = server?.account, known != snap.info.account { scans = [:] }
        state = snap.state
        server = snap.info
        readOnly = false
        applyPrices(snap.info)
        TrustedClock.sync(serverTime: snap.info.serverTime)
        ServerStoreCache.save(snap)
        SeasonModel.shared.syncServer(snap.info, replace: snap.info.imported || UserDefaults.standard.bool(forKey: Self.importedKey))
        LookShelf.takeOff(snap.info)
        for id in snap.info.cosmetics where AvatarCatalog.def(id) != nil { AvatarModel.shared.grant(id) }
        adminHandler?(snap.info.isAdmin ?? false)
    }

    private func applyPrices(_ info: ServerStoreInfo) {
        SeasonStart.shared.replace(info.seasonStart)
        var groups: [String: [String: Int]] = info.prices ?? [:]
        if let ev = info.events { groups["events"] = ["rotation": ev.rotation, "nextDay": ev.nextDay] }
        guard groups != appliedPrices else { return }
        appliedPrices = groups
        ServerPriceBook.shared.replace(groups)
        priceVersion += 1
    }

    @ObservationIgnored private var appliedPrices: [String: [String: Int]] = [:]
    private(set) var priceVersion = 0

    private func run<T>(_ call: () async throws -> T) async -> T? {
        problem = nil
        guard canSpend else {
            await refreshServer()
            guard canSpend else { problem = offlineText; return nil }
            return await runOnce(call)
        }
        return await runOnce(call)
    }

    private func runOnce<T>(_ call: () async throws -> T) async -> T? {
        do { return try await call() } catch OnlineError.offline {
            readOnly = true
            problem = offlineText
            return nil
        } catch OnlineError.notSignedIn {
            readOnly = true
            problem = offlineText
            return nil
        } catch {
            problem = problemText(error)
            return nil
        }
    }

    private func settleAccount() async {
        guard let remote, let info = server else { return }
        if settledAccount != info.account {
            settledAccount = info.account
            await importLocal(remote, info: info)
            let retired: Set<String> = Set(RetiredCosmetics.refunds.map(\.id))
            if !(server?.cosmetics ?? []).filter({ (id: String) -> Bool in retired.contains(id) }).isEmpty,
               let data = try? await remote.online.storeClaimRefunds(), let snap = try? remote.snapshot(data) {
                adopt(snap)
            }
            accountArrived?()
        }
        await payOwedMoney()
        if UserDefaults.standard.string(forKey: Self.adClaimKey) != nil { _ = await claimAdGold() }
        await payMissionGold()
        if levelAsked > (server?.levelGoldPaid ?? 0) { await claimLevel(levelAsked) }
    }

    private static let importedKey = "ledger.store.importedLocal"

    private func importLocal(_ remote: ServerStore, info: ServerStoreInfo) async {
        guard !info.imported, !UserDefaults.standard.bool(forKey: Self.importedKey) else { return }
        let local: StoreState = await vault.state()
        let export: LocalStoreExport = LocalStoreImport.export(local)
        if export.isEmpty { UserDefaults.standard.set(true, forKey: Self.importedKey); return }
        guard let payload = try? JSONEncoder().encode(export) else { return }
        guard let data = try? await remote.online.storeImport(device: DeviceIdentity.current, payload: payload),
              let out = try? remote.body(ServerImport.self, data) else { return }
        if out.imported || out.reason == "device" {
            UserDefaults.standard.set(true, forKey: Self.importedKey)
            await vault.wipeAfterImport()
        }
        if let snap = try? remote.snapshot(data) { adopt(snap) }
    }

    private func payOwedMoney() async {
        guard let remote, canSellForCash, let owed = server?.unpaidMoney, !owed.isEmpty else { return }
        var paid: [String] = []
        for m in owed {
            switch m.kind {
            case "prize":
                moneyPrizeHandler?(m.amount, m.id)
                paid.append(m.id)
            default:
                _ = moneyPackHandler?(m.pack ?? MoneyPacks.free.id, m.id)
                paid.append(m.id)
            }
        }
        _ = try? await remote.online.storeConfirmMoney(paid)
        server?.unpaidMoney.removeAll { (m: ServerStoreInfo.UnpaidMoney) -> Bool in paid.contains(m.id) }
    }

    private func confirmMoney(_ ids: [String]) async {
        guard let remote, !ids.isEmpty else { return }
        _ = try? await remote.online.storeConfirmMoney(ids)
        server?.unpaidMoney.removeAll { (m: ServerStoreInfo.UnpaidMoney) -> Bool in ids.contains(m.id) }
    }

    func accountToken() async -> UUID? {
        guard let remote, let id = await remote.account() else { return nil }
        return UUID(uuidString: id)
    }

    func deliver(_ item: PurchaseItem, receipt: PurchaseReceipt) async -> PurchaseDeliveryResult? {
        problem = nil
        guard let remote else {
            do {
                let result: PurchaseDeliveryResult = try await store.deliver(item, transactionID: receipt.transactionID)
                state = result.state
                return result
            } catch { problem = problemText(error); return nil }
        }
        guard let data = await runOnce({ try await remote.online.storePurchase(jws: receipt.jws) }),
              let out = try? remote.body(ServerPurchase.self, data) else { return nil }
        if let snap = try? remote.snapshot(data) { adopt(snap) }
        let granted: Bool = out.granted ?? false
        return PurchaseDeliveryResult(state: state, delivered: granted, gold: granted ? (out.gold ?? 0) : 0, passTiers: granted ? (out.passTiers ?? 0) : 0)
    }

    @discardableResult
    func revoke(_ receipt: PurchaseReceipt) async -> Bool {
        guard let remote else {
            state = await store.revoke(transactionID: receipt.transactionID)
            return true
        }
        guard let data = await runOnce({ try await remote.online.storePurchase(jws: receipt.jws) }) else { return false }
        if let snap = try? remote.snapshot(data) { adopt(snap) }
        return true
    }

    private static let serviceIDs: [String] = ["usernameChange", "companyNameSkip"]

    private func serviceID(price: Int) -> String {
        Self.serviceIDs.first { (id: String) -> Bool in GoldPrices.service(id) == price } ?? Self.serviceIDs[0]
    }

    @discardableResult
    func buy(_ good: GoldGood, paidBoxesAllowed: Bool) async -> Bool {
        let done: Bool = await spend(good, paidBoxesAllowed: paidBoxesAllowed)
        if done { Analytics.shared.track(.goldSpend, ["kind": .text(good.analyticsKind), "price": .int(good.price)]) }
        return done
    }

    private func spend(_ good: GoldGood, paidBoxesAllowed: Bool) async -> Bool {
        problem = nil
        if AccountGate.shared.stops(.spendGold) { return false }
        guard adminPowers || available >= good.price else { problem = StoreError.notEnoughGold(missing: good.price - available).errorDescription; return false }
        if let remote { return await buyOnServer(good, remote: remote, paidBoxesAllowed: paidBoxesAllowed) }
        do {
            switch good {
            case .boxBundle(let b):
                state = try await store.buyBoxBundle(b.id, paidBoxesAllowed: paidBoxesAllowed)
            case .cosmetic(let c):
                state = try await store.buyCosmetic(c.id, owned: SeasonModel.shared.pass.owned)
                SeasonModel.shared.grantOwned(c.id)
            case .deal(let d):
                state = try await store.buyOffer(.deal(id: d.id, price: d.price), owned: ownedItems, paidBoxesAllowed: paidBoxesAllowed)
                SeasonModel.shared.grantOwned(d.id)
            case .limited(let p):
                state = try await store.buyOffer(.limited(id: p.id, price: p.price), owned: ownedItems, paidBoxesAllowed: paidBoxesAllowed)
                SeasonModel.shared.grantOwned(p.id)
            case .itemSet(let b):
                state = try await store.buyOffer(.itemSet(id: b.id), owned: ownedItems, paidBoxesAllowed: paidBoxesAllowed)
                for c in b.items { SeasonModel.shared.grantOwned(c.id) }
            case .starter:
                state = try await store.buyOffer(.starter, owned: ownedItems, paidBoxesAllowed: paidBoxesAllowed)
            case .service(_, let price):
                state = try await store.spendGold(price)
            case .username(let price):
                state = try await store.spendGold(price)
            case .moneyPack(let pack):
                guard canSellForCash else { problem = "Open a game to buy money."; return false }
                state = try await store.spendGold(pack.gold)
                guard moneyPackHandler?(pack.id, UUID().uuidString) != nil else {
                    state = await store.grant(boxes: [], gold: pack.gold)
                    problem = "The money could not be paid, so your gold was returned."
                    return false
                }
            }
            return true
        } catch { problem = problemText(error); return false }
    }

    private func buyOnServer(_ good: GoldGood, remote: ServerStore, paidBoxesAllowed: Bool) async -> Bool {
        let request: String = UUID().uuidString
        let kind: String
        let id: String
        switch good {
        case .boxBundle(let b):
            guard paidBoxesAllowed else { problem = StoreError.paidBoxesUnavailable.errorDescription; return false }
            kind = "bundle"; id = b.id
        case .cosmetic(let c): kind = "cosmetic"; id = c.id
        case .deal(let d): kind = "deal"; id = d.id
        case .limited(let p): kind = "limited"; id = p.id
        case .itemSet(let b): kind = "itemset"; id = b.id
        case .starter:
            guard paidBoxesAllowed else { problem = StoreError.paidBoxesUnavailable.errorDescription; return false }
            kind = "starter"; id = "starter"
        case .service(_, let price): kind = "service"; id = serviceID(price: price)
        case .username: kind = "service"; id = "usernameChange"
        case .moneyPack(let pack):
            guard canSellForCash else { problem = "Open a game to buy money."; return false }
            let used: Int = server?.moneyWeek.used ?? 0
            guard adminPowers || MoneyPacks.fitsThisWeek(pack, used: used) else {
                let room: Int = MoneyPacks.weeklyRoom(used: used)
                problem = room == 0 ? "You have bought all the money allowed this week. Try again in a few days."
                    : "This week you can spend \(room) more gold on money."
                return false
            }
            kind = "money"; id = pack.id
        }
        guard let data = await run({ try await remote.online.storeBuy(kind: kind, id: id, request: request) }) else { return false }
        if let snap = try? remote.snapshot(data) { adopt(snap) }
        switch good {
        case .cosmetic(let c): SeasonModel.shared.grantOwned(c.id)
        case .deal(let d): SeasonModel.shared.grantOwned(d.id)
        case .limited(let p): SeasonModel.shared.grantOwned(p.id)
        case .itemSet(let b): for c in b.items { SeasonModel.shared.grantOwned(c.id) }
        case .moneyPack(let pack):
            let claim: String = (try? remote.body(ServerSpend.self, data))?.claimID ?? request
            if moneyPackHandler?(pack.id, claim) != nil { await confirmMoney([claim]) }
        default: break
        }
        return true
    }

    @discardableResult
    func claimFreeMoney() async -> Bool {
        problem = nil
        if AccountGate.shared.stops(.claimGold) { return false }
        guard canSellForCash else { problem = "Open a game to get money."; return false }
        guard let remote else { return moneyPackHandler?(MoneyPacks.free.id, UUID().uuidString) != nil }
        let request: String = UUID().uuidString
        guard let data = await run({ try await remote.online.storeFreeMoney(request: request) }) else { return false }
        if let snap = try? remote.snapshot(data) { adopt(snap) }
        let claim: String = (try? remote.body(ServerSpend.self, data))?.claimID ?? request
        guard moneyPackHandler?(MoneyPacks.free.id, claim) != nil else { return false }
        await confirmMoney([claim])
        return true
    }

    func openBoxes(_ kind: BoxKind, count: Int, paidBoxesAllowed: Bool) async -> BoxOpening? {
        if AccountGate.shared.stops(.openBoxes) { return nil }
        guard !opening else { return nil }
        opening = true
        defer { opening = false }
        problem = nil
        if let remote { return await openOnServer(kind, count: count, paidBoxesAllowed: paidBoxesAllowed, remote: remote) }
        do {
            let out = try await store.openBoxes(kind, count: count, owned: SeasonModel.shared.pass.owned, paidBoxesAllowed: paidBoxesAllowed)
            state = out.state
            SeasonModel.shared.keep(out.results)
            for r in out.results {
                if case .money(let amount) = r.content { moneyPrizeHandler?(amount, UUID().uuidString) }
            }
            grantCollections(out.completed)
            pendingOpening = out
            return out
        } catch { problem = problemText(error); return nil }
    }

    private func openOnServer(_ kind: BoxKind, count: Int, paidBoxesAllowed: Bool, remote: ServerStore) async -> BoxOpening? {
        if kind.isPaid && !paidBoxesAllowed { problem = StoreError.paidBoxesUnavailable.errorDescription; return nil }
        let request: String = UUID().uuidString
        let n: Int = min(10, max(1, count))
        guard let data = await run({ try await remote.online.storeOpen(kind: kind.rawValue, count: n, request: request) }),
              let rolled = try? remote.body(ServerBoxOpening.self, data) else { return nil }
        return await finishServerOpening(kind, rolled: rolled, data: data, remote: remote)
    }

    private func finishServerOpening(_ kind: BoxKind, rolled: ServerBoxOpening, data: Data, remote: ServerStore) async -> BoxOpening {
        if let snap = try? remote.snapshot(data) { adopt(snap) }
        var paid: [String] = []
        SeasonModel.shared.keep(rolled.results.map(\.result))
        for roll in rolled.results {
            if roll.content.type == "money", let claim = roll.content.claimID, canSellForCash {
                moneyPrizeHandler?(roll.content.amount ?? 0, claim)
                paid.append(claim)
            }
        }
        await confirmMoney(paid)
        let completed: [ArtifactCollection] = rolled.completed.compactMap { (id: String) -> ArtifactCollection? in ArtifactCatalog.collection(id) }
        grantCollections(completed)
        let out = BoxOpening(kind: kind, results: rolled.results.map(\.result), state: state, completed: completed)
        pendingOpening = out
        return out
    }

    private var xrayOffline: String { "X-ray needs a connection to the server." }

    func loadScans() async {
        guard let remote else { return }
        guard let data = await run({ try await remote.online.storeXRayPending() }),
              let found = try? remote.body([String: ServerXRay].self, data) else { return }
        var next: [String: XRayScan] = [:]
        for (key, x) in found {
            if let k = BoxKind(rawValue: key) { next[key] = XRayScan(kind: k, result: x.result, price: x.price) }
        }
        scans = next
    }

    @discardableResult
    func scan(_ kind: BoxKind) async -> XRayScan? {
        problem = nil
        if AccountGate.shared.stops(.openBoxes) { return nil }
        guard kind.isPaid else { return nil }
        guard let remote else { problem = xrayOffline; return nil }
        guard let data = await run({ try await remote.online.storeXRayScan(kind: kind.rawValue) }),
              let found = try? remote.body(ServerXRay.self, data) else { return nil }
        let scan = XRayScan(kind: kind, result: found.result, price: found.price)
        scans[kind.rawValue] = scan
        return scan
    }

    func buyScan(_ kind: BoxKind) async -> BoxOpening? {
        if AccountGate.shared.stops(.openBoxes) { return nil }
        guard !opening else { return nil }
        opening = true
        defer { opening = false }
        problem = nil
        guard let remote else { problem = xrayOffline; return nil }
        let request: String = UUID().uuidString
        guard let data = await run({ try await remote.online.storeXRayBuy(kind: kind.rawValue, request: request) }),
              let rolled = try? remote.body(ServerBoxOpening.self, data) else { return nil }
        scans[kind.rawValue] = nil
        if rolled.stale == true {
            if let snap = try? remote.snapshot(data) { adopt(snap) }
            problem = "You already have this item, so nothing was charged. Scan the box again."
            return nil
        }
        return await finishServerOpening(kind, rolled: rolled, data: data, remote: remote)
    }

    var canSellForCash: Bool { purse?() != nil }

    var auctionsOpen: Bool { remote == nil || !readOnly }

    func quickPrice(_ item: ArtifactItem) -> Int {
        AuctionRules.quickSalePrice(ArtifactCatalog.def(item.defID)?.rarity ?? .common, priceLevel: priceLevel)
    }

    @discardableResult
    func quickSell(_ items: [ArtifactItem]) async -> Int? {
        problem = nil
        if AccountGate.shared.stops(.spendGold) { return nil }
        guard canSellForCash else { problem = "Open a game to sell for cash."; return nil }
        if let remote {
            let request: String = UUID().uuidString
            let pieces: [ServerPiece] = items.map { (i: ArtifactItem) -> ServerPiece in ServerPiece(defID: i.defID, serial: i.serial) }
            guard let data = await run({ try await remote.online.storeQuickSell(pieces, request: request) }),
                  let out = try? remote.body(ServerQuickSale.self, data) else { return nil }
            if let snap = try? remote.snapshot(data) { adopt(snap) }
            let cash: Int = out.sold.reduce(0) { (sum: Int, s: ServerQuickSale.Sold) -> Int in
                sum + AuctionRules.quickSalePrice(BoxRarity(rawValue: s.rarity ?? "") ?? .common, priceLevel: priceLevel)
            }
            let what: String = out.sold.count == 1 ? (ArtifactCatalog.def(out.sold[0].defID)?.name ?? "artifact") : "\(out.sold.count) artifacts"
            cashHandler?(cash, "quick|" + request, "Quick sale: " + what)
            return cash
        }
        do {
            let out = try await store.quickSell(itemIDs: items.map(\.id), priceLevel: priceLevel)
            state = out.state
            let what: String = out.sold.count == 1 ? (ArtifactCatalog.def(out.sold[0].defID)?.name ?? "artifact") : "\(out.sold.count) artifacts"
            cashHandler?(out.cash, "quick|" + UUID().uuidString, "Quick sale: " + what)
            return out.cash
        } catch { problem = problemText(error); return nil }
    }

    func acknowledgeOpening() { pendingOpening = nil }

    func receiveDaily(boxes: [BoxKind], gold: Int) {
        guard remote == nil else { return }
        Task { state = await store.grant(boxes: boxes, gold: gold) }
    }

    func receiveAccount(_ reward: AccountReward) {
        guard remote == nil, let rewardHandler else { return }
        rewardHandler(reward) { (grant: RewardGrant?) -> Void in
            guard let grant, grant.gold > 0 || grant.boxes > 0 else { return }
            Task { @MainActor in self.state = await self.store.grant(boxes: Array(repeating: BoxKind.free, count: grant.boxes), gold: grant.gold) }
        }
    }

    func claimLoginDay() async -> ServerLoginDay? {
        guard let remote else { return nil }
        if server == nil || readOnly { await load() }
        guard canSpend, let data = await runOnce({ try await remote.online.storeClaimLogin() }),
              let out = try? remote.body(ServerLoginDay.self, data) else { return nil }
        if let snap = try? remote.snapshot(data) { adopt(snap) }
        return out
    }

    func claimRaceGold(week: Int) async -> (gold: Int, settled: Bool) {
        await claimFriendGold { (online: SupabaseOnlineService) async throws -> Data in try await online.storeClaimRace(week: week) }
    }

    func joinRaceStake() async -> Bool {
        problem = nil
        let key: String = OnlineActions.shared.makeKey()
        return await claimFriendGold { (online: SupabaseOnlineService) async throws -> Data in try await online.storeJoinRaceStake(request: key) }.settled
    }

    func claimRaceStake(week: Int) async -> (gold: Int, settled: Bool) {
        problem = nil
        return await claimFriendGold { (online: SupabaseOnlineService) async throws -> Data in try await online.storeClaimRaceStake(week: week) }
    }

    func claimChallengeGold(_ id: String) async -> (gold: Int, settled: Bool) {
        await claimFriendGold { (online: SupabaseOnlineService) async throws -> Data in try await online.storeClaimChallenge(id) }
    }

    private func claimFriendGold(_ call: (SupabaseOnlineService) async throws -> Data) async -> (gold: Int, settled: Bool) {
        guard let remote else { return (0, false) }
        guard canSpend else { problem = offlineText; return (0, false) }
        do {
            let data: Data = try await call(remote.online)
            if let snap = try? remote.snapshot(data) { adopt(snap) }
            return ((try? remote.body(ServerGold.self, data))?.gold ?? 0, true)
        } catch OnlineError.rejected(let why) {
            problem = why
            return (0, why == StoreWireText.alreadyClaimed || why == StoreWireText.noReward)
        } catch {
            problem = problemText(error)
            return (0, false)
        }
    }

    @discardableResult
    func giveAway(_ item: ArtifactItem) async -> Bool {
        problem = nil
        guard remote != nil else {
            do { state = try await store.giveAway(itemID: item.id); return true } catch { problem = problemText(error); return false }
        }
        guard canSpend else { problem = offlineText; return false }
        guard state.cabinet.contains(item.id), TradeRules.isSellable(item) else { problem = "That piece cannot be sent."; return false }
        var s: StoreState = state
        s.cabinet.remove(item.id)
        state = s
        return true
    }

    func receiveGift(_ item: ArtifactItem) async {
        guard remote != nil else {
            let out = await store.receiveGift(item)
            state = out.state
            grantCollections(out.completed)
            return
        }
        var s: StoreState = state
        let done: [ArtifactCollection] = s.cabinet.addAcquired(item)
        state = s
        grantCollections(done)
    }

    func receiveSeason(_ r: SeasonReward, track: SeasonPass.Track = .free, tier: Int = 0, season: Int? = nil) {
        if let remote {
            guard tier > 0 else { return }
            let pass: SeasonPass = SeasonModel.shared.pass
            Task { await claimPassOnServer(remote, season: pass.seasonNumber, track: track, tier: tier, seasonXP: pass.reportedXP) }
            return
        }
        if r.kind == .profileCard || r.kind == .companyCard || r.kind == .artifact {
            let roll: Double = CardCatalog.roll("season|\(SeasonModel.shared.pass.season)|" + r.id)
            Task { state = await store.grantCard(defID: r.id, roll: roll) }
            return
        }
        guard r.kind == .box || r.kind == .gold else { return }
        receiveAccount(.seasonTier(season: season ?? SeasonModel.shared.pass.seasonNumber, track: track, tier: tier, reward: r))
    }

    func receiveSeasonBonus(_ prize: SeasonBonusTrack.Prize, after: Int, through: Int, premium: Bool) {
        if let remote {
            let pass: SeasonPass = SeasonModel.shared.pass
            Task { await claimBonusOnServer(remote, season: pass.seasonNumber, seasonXP: pass.reportedTotalXP) }
            return
        }
        guard !prize.isEmpty else { return }
        receiveAccount(.seasonBonus(season: SeasonModel.shared.pass.seasonNumber, after: after, through: through, premium: premium))
    }

    private func claimBonusOnServer(_ remote: ServerStore, season: Int, seasonXP: Int) async {
        do {
            let data: Data = try await remote.online.storeClaimPassBonus(season: season, seasonXP: seasonXP)
            let out: ServerPassBonus? = try? remote.body(ServerPassBonus.self, data)
            SeasonModel.shared.serverBonusDone(claimed: out?.claimed)
            if let snap = try? remote.snapshot(data) { adopt(snap) }
        } catch OnlineError.rejected(let why) {
            let already: Bool = why == StoreWireText.alreadyClaimed
            SeasonModel.shared.serverBonusDone(claimed: nil, why: already ? nil : why)
            if !already { problem = why }
        } catch {
            problem = problemText(error)
            SeasonModel.shared.serverBonusDone(claimed: nil, why: problem)
        }
    }

    private func claimPassOnServer(_ remote: ServerStore, season: Int, track: SeasonPass.Track, tier: Int, seasonXP: Int) async {
        do {
            let data: Data = try await remote.online.storeClaimPass(season: season, track: track.rawValue, tier: tier, seasonXP: seasonXP)
            if let snap = try? remote.snapshot(data) { adopt(snap) }
            if let out = try? remote.body(ServerPassClaim.self, data) {
                grantCollections(out.completed.compactMap { (id: String) -> ArtifactCollection? in ArtifactCatalog.collection(id) })
            }
            SeasonModel.shared.serverClaimDone(track, tier: tier, kept: true, paid: true)
        } catch OnlineError.rejected(let why) {
            let already: Bool = why == StoreWireText.alreadyClaimed
            SeasonModel.shared.serverClaimDone(track, tier: tier, kept: already, paid: false, why: why)
            if !already { problem = why }
        } catch {
            problem = problemText(error)
            SeasonModel.shared.serverClaimDone(track, tier: tier, kept: false, paid: false, why: problem)
        }
    }

    private static let levelCardsKey = "ledger.cards.levelGranted"

    private static let levelGoldKey = "ledger.level.goldPaid"

    private static let milestoneGoldKey = "ledger.milestone.goldPaid"

    private static let milestoneWaitingKey = "ledger.milestone.goldWaiting"

    var paysMilestoneGold: Bool { remote == nil }

    func receiveMilestoneGold(_ id: String, _ gold: Int) {
        guard gold > 0 else { return }
        var done: Set<String> = Set(UserDefaults.standard.stringArray(forKey: Self.milestoneGoldKey) ?? [])
        guard !done.contains(id) else { return }
        guard remote == nil else {
            UserDefaults.standard.set(UserDefaults.standard.integer(forKey: Self.milestoneWaitingKey) + gold, forKey: Self.milestoneWaitingKey)
            return
        }
        done.insert(id)
        UserDefaults.standard.set(Array(done), forKey: Self.milestoneGoldKey)
        Task { state = await store.grant(boxes: [], gold: gold) }
    }

    private func receiveLevelGold(_ level: Int) {
        let paid: Int = UserDefaults.standard.integer(forKey: Self.levelGoldKey)
        guard level > paid else { return }
        let gold: Int = LevelRewards.due(from: paid, to: level).reduce(0) { (sum: Int, r: LevelRewards.Reward) -> Int in sum + r.gold }
        UserDefaults.standard.set(level, forKey: Self.levelGoldKey)
        guard gold > 0 else { return }
        Task { state = await store.grant(boxes: [], gold: gold) }
    }

    func receiveLevel(_ level: Int) {
        AvatarModel.shared.note(rank: 0, badges: [], level: level)
        if remote != nil {
            guard level > levelAsked else { return }
            levelAsked = level
            if let paid = server?.levelGoldPaid, level <= paid { return }
            Task { await claimLevel(level) }
            return
        }
        receiveLevelGold(level)
        let done: Set<String> = Set(UserDefaults.standard.stringArray(forKey: Self.levelCardsKey) ?? [])
        let due: [CardCatalog.LevelReward] = CardCatalog.levelRewards(upTo: level).filter { (r: CardCatalog.LevelReward) -> Bool in !done.contains(r.defID) }
        guard !due.isEmpty else { return }
        UserDefaults.standard.set(Array(done.union(due.map(\.defID))), forKey: Self.levelCardsKey)
        Task {
            for r in due { state = await store.grantCard(defID: r.defID, roll: CardCatalog.roll("level|" + r.defID)) }
        }
    }

    private func claimLevel(_ level: Int) async {
        guard let remote, canSpend, let data = try? await remote.online.storeClaimLevel(level) else { return }
        if let snap = try? remote.snapshot(data) { adopt(snap) }
        if let out = try? remote.body(ServerLevelClaim.self, data) {
            grantCollections(out.completed.compactMap { (id: String) -> ArtifactCollection? in ArtifactCatalog.collection(id) })
        }
    }

    private func grantCollections(_ done: [ArtifactCollection]) {
        for c in done { SeasonModel.shared.own(c.rewardID) }
    }

    var isAdmin: Bool { server?.isAdmin ?? MockOnlineService.previewAdmin }
    var adminPowers: Bool { isAdmin && !viewAsFree }

    func setViewAsFree(_ on: Bool) {
        guard viewAsFree != on else { return }
        viewAsFree = on
        UserDefaults.standard.set(on, forKey: Self.viewAsFreeKey)
        adminHandler?(isAdmin)
    }
    var isSupporter: Bool { server?.supporter ?? false }
    var adTerms: ServerStoreInfo.AdTerms? { server?.ads }

    private var ownedItems: Set<String> { SeasonModel.shared.pass.owned }

    var deals: [StoreDeal] {
        guard remote != nil else { return GoldDeals.daily(day: SeasonCatalog.today(), owned: ownedItems) }
        return (server?.deals?.items ?? []).compactMap { (i: ServerStoreInfo.Deals.Item) -> StoreDeal? in
            guard !ownedItems.contains(i.id), GoldCosmetics.isDrawn(i.id), let c = GoldCosmetics.cosmetic(i.id) else { return nil }
            return StoreDeal(item: c, basePrice: i.base, percent: i.percent, price: i.price)
        }
    }

    var dealsEnd: Date {
        guard remote != nil, let at = server?.deals?.endsAt else { return StoreTimer.nextServerDay }
        return Date(timeIntervalSince1970: at)
    }

    var limited: [SeasonPick] {
        guard remote != nil else { return GoldDeals.seasonPicks(season: GoldDeals.seasonNumber(), owned: ownedItems) }
        return (server?.limited?.items ?? []).compactMap { (i: ServerStoreInfo.Limited.Item) -> SeasonPick? in
            guard !ownedItems.contains(i.id), GoldCosmetics.isDrawn(i.id), let c = GoldCosmetics.cosmetic(i.id) else { return nil }
            return SeasonPick(item: c, price: i.price)
        }
    }

    var limitedDaysLeft: Int { remote != nil ? (server?.limited?.daysLeft ?? 0) : GoldDeals.daysLeft() }

    var itemSets: [ItemBundle] {
        guard remote != nil else { return GoldDeals.itemBundles(day: SeasonCatalog.today(), owned: ownedItems) }
        return (server?.itemSets ?? []).compactMap { (s: ServerStoreInfo.ItemSet) -> ItemBundle? in
            let matching: MatchingSet? = MatchingSets.set(s.id)
            let kind: SeasonReward.Kind? = matching == nil ? SeasonReward.Kind(rawValue: s.id) : .theme
            guard let kind, s.items.allSatisfy(GoldCosmetics.isDrawn) else { return nil }
            let items: [GoldCosmetic] = s.items.filter { !ownedItems.contains($0) }.compactMap { GoldCosmetics.cosmetic($0) }
            guard items.count >= 2 else { return nil }
            return ItemBundle(kind: kind, items: items, singlesPrice: s.singles, price: s.price, percent: s.percent,
                              setID: matching?.id ?? "", name: matching?.title ?? "", full: matching?.items.count ?? GoldDeals.bundleSize)
        }
    }

    var starter: StarterPack? {
        guard remote != nil else { return state.starterBought == true ? nil : GoldDeals.starter }
        guard let s = server?.starter, !s.bought else { return nil }
        return StarterPack(boxes: GoldDeals.starterBoxes, singlesPrice: s.singles, price: s.price, percent: s.percent)
    }

    var eventBoxes: [EventBox] {
        _ = priceVersion
        return EventBoxes.current()
    }

    var eventsEnd: Date {
        _ = priceVersion
        let left: Int = max(0, EventBoxes.nextChangeDay() - EventBoxes.utcDay())
        var cal: Calendar = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC") ?? cal.timeZone
        return cal.date(byAdding: .day, value: left, to: cal.startOfDay(for: TrustedClock.now())) ?? TrustedClock.now()
    }

    @discardableResult
    func setPrice(kind: String, id: String, price: Int?) async -> Bool {
        guard let remote, isAdmin else { return false }
        guard let data = await run({ try await remote.online.storeSetPrice(kind: kind, id: id, price: price) }) else { return false }
        if let snap = try? remote.snapshot(data) { adopt(snap) }
        return true
    }

    var adminServer: SupabaseOnlineService? { isAdmin ? remote?.online : nil }

    func adoptAdminAnswer(_ data: Data) {
        guard let remote, let snap = try? remote.snapshot(data) else { return }
        adopt(snap)
    }

    enum AdGold: Equatable { case paid(Int), wait(Int), doneToday, checking, failed }

    private static let adClaimKey = "ledger.store.adClaim"
    private static let adCheckTries = 4

    func adVerification() async -> AdVerification? {
        guard let remote, let user = await remote.online.signedInUserID() else { return nil }
        return AdVerification(userID: user.lowercased(), claim: UUID().uuidString)
    }

    func claimAdGold(claim watched: String? = nil) async -> AdGold {
        let claim: String = watched ?? UserDefaults.standard.string(forKey: Self.adClaimKey) ?? UUID().uuidString
        UserDefaults.standard.set(claim, forKey: Self.adClaimKey)
        guard let remote else {
            UserDefaults.standard.removeObject(forKey: Self.adClaimKey)
            state = await store.grant(boxes: [], gold: 1)
            return .paid(1)
        }
        let tries: Int = watched == nil ? 1 : Self.adCheckTries
        for attempt in 1...tries {
            guard let data = await run({ try await remote.online.storeClaimAd(claim: claim) }),
                  let out = try? remote.body(ServerGoldClaim.self, data) else { return .failed }
            if let snap = try? remote.snapshot(data) { adopt(snap) }
            if out.reason == "unverified" {
                if attempt < tries { try? await Task.sleep(nanoseconds: 3_000_000_000) }
                continue
            }
            UserDefaults.standard.removeObject(forKey: Self.adClaimKey)
            if out.ok { return .paid(out.gold ?? 0) }
            if out.reason == "cooldown" { return .wait(max(1, out.wait ?? 60)) }
            return .doneToday
        }
        return .checking
    }

    private static let missionKey = "ledger.store.missionGold"

    private var owedMissions: [OwedMissionGold] {
        get {
            guard let d = UserDefaults.standard.data(forKey: Self.missionKey) else { return [] }
            return (try? JSONDecoder().decode([OwedMissionGold].self, from: d)) ?? []
        }
        set {
            if newValue.isEmpty { UserDefaults.standard.removeObject(forKey: Self.missionKey) }
            else if let d = try? JSONEncoder().encode(Array(newValue.suffix(40))) { UserDefaults.standard.set(d, forKey: Self.missionKey) }
        }
    }

    func receiveMission(id: String, period: String, gold: Int) {
        guard gold > 0 else { return }
        guard remote != nil else { receiveDaily(boxes: [], gold: gold); return }
        var owed: [OwedMissionGold] = owedMissions
        let entry = OwedMissionGold(id: id, period: period, gold: gold)
        if !owed.contains(entry) { owed.append(entry) }
        owedMissions = owed
        Task { await payMissionGold() }
    }

    private func payMissionGold() async {
        guard let remote, canSpend else { return }
        for m in owedMissions {
            do {
                let data: Data = try await remote.online.storeClaimMission(id: m.id, period: m.period, gold: m.gold)
                if let snap = try? remote.snapshot(data) { adopt(snap) }
                if let found = (try? remote.body(ServerGoldClaim.self, data))?.cosmetic, !found.isEmpty {
                    SeasonModel.shared.grantOwned(found)
                    lootHandler?(found)
                }
            } catch OnlineError.linkAccount {
                return
            } catch OnlineError.rejected(_) {
            } catch {
                return
            }
            owedMissions = owedMissions.filter { (o: OwedMissionGold) -> Bool in o != m }
        }
    }

    func refreshAuctions() async {
        guard let p = purse?() else { return }
        apply(await market.refresh(cash: p.cash, priceLevel: p.priceLevel))
    }

    private func apply(_ snap: AuctionsSnapshot) {
        auctions = snap
        if remote == nil { state = snap.state } else if let server = snap.server { adopt(server) }
        holdHandler?(lockedCash)
        for s in snap.settled {
            grantCollections(s.completed)
            if s.cash != 0 { cashHandler?(s.cash, s.auctionID + "|" + s.status.rawValue, cashLabel(for: s)) }
            notes.append(note(for: s))
        }
    }

    private func pieceName(_ s: AuctionSettlement) -> String {
        (ArtifactCatalog.def(s.item.defID)?.name ?? "Piece") + ", " + ArtifactCatalog.label(s.item)
    }

    private func cashLabel(for s: AuctionSettlement) -> String {
        (s.seller == GoldVault.meID ? "Auction sale: " : "Auction purchase: ") + (ArtifactCatalog.def(s.item.defID)?.name ?? "artifact")
    }

    private func note(for s: AuctionSettlement) -> String {
        let piece: String = pieceName(s)
        let youSold: Bool = s.seller == GoldVault.meID
        switch s.status {
        case .sold where youSold:
            return "Sold: \(piece) for \(money(s.price)). After the \(money(s.fee)) fee you received \(money(s.price - s.fee))."
        case .sold:
            return "Won: \(piece) for \(money(s.price)). It is under Cards and collectibles."
        case .unsold where youSold:
            return "Not sold: \(piece). It is back under Cards and collectibles."
        default:
            return "Ended: \(piece)."
        }
    }

    func clearNotes() { notes = [] }

    private func settle(_ result: WriteResult, cash: Int) async -> Bool {
        switch result {
        case .done:
            apply(await market.refresh(cash: cash, priceLevel: priceLevel))
            return true
        case .rolledBack(let voice):
            problem = voice.text
            return false
        case .pending:
            return true
        }
    }

    @discardableResult
    func bid(_ auctionID: String, amount: Int) async -> Bool {
        problem = nil
        guard let p = purse?() else { problem = "Open a game to bid."; return false }
        let title: String = auctions?.auctions.first(where: { $0.id == auctionID }).map { ArtifactCatalog.def($0.item.defID)?.name ?? "the piece" } ?? "the piece"
        let spec = WriteSpec(op: "place_bid", args: ["auction": .string(auctionID), "amount": .number(Double(amount)), "cash": .number(Double(p.cash))],
                             label: "Bid \(money(amount)) on \(title)", scope: "auction:" + auctionID, overlay: .figure(delta: Double(amount)))
        return await settle(await OnlineActions.shared.perform(spec), cash: p.cash)
    }

    @discardableResult
    func setLimit(_ auctionID: String, limit: Int) async -> Bool {
        problem = nil
        guard let p = purse?() else { problem = "Open a game to bid."; return false }
        do {
            let key: String = OnlineActions.shared.makeKey()
            apply(try await market.setLimit(auctionID: auctionID, limit: limit, cash: p.cash, key: key))
            return true
        } catch { problem = problemText(error); return false }
    }

    @discardableResult
    func buyNow(_ auctionID: String) async -> Bool {
        problem = nil
        guard let p = purse?() else { problem = "Open a game to buy."; return false }
        let title: String = auctions?.auctions.first(where: { $0.id == auctionID }).map { ArtifactCatalog.def($0.item.defID)?.name ?? "the piece" } ?? "the piece"
        let spec = WriteSpec(op: "buy_now", args: ["auction": .string(auctionID), "cash": .number(Double(p.cash))],
                             label: "Buy \(title)", scope: "auction:" + auctionID, overlay: nil)
        return await settle(await OnlineActions.shared.perform(spec), cash: p.cash)
    }

    @discardableResult
    func list(itemID: String, startPrice: Int, reserve: Int?, buyNow: Int?, duration: AuctionDuration) async -> Bool {
        problem = nil
        do {
            let key: String = OnlineActions.shared.makeKey()
            apply(try await market.list(itemID: itemID, startPrice: startPrice, reserve: reserve, buyNow: buyNow, duration: duration, key: key))
            return true
        } catch { problem = problemText(error); return false }
    }

    @discardableResult
    func cancel(_ auctionID: String) async -> Bool {
        problem = nil
        do {
            let key: String = OnlineActions.shared.makeKey()
            apply(try await market.cancel(auctionID: auctionID, key: key))
            return true
        } catch { problem = problemText(error); return false }
    }

    func name(of playerID: String) -> String { auctions?.names[playerID] ?? "A player" }
}

@MainActor enum LocalStoreImport {
    static func export(_ local: StoreState) -> LocalStoreExport {
        let pass: SeasonPass = SeasonModel.shared.pass
        let premium: Int = SeasonModel.shared.premiumSeason == pass.season ? pass.seasonNumber : 0
        let streak: LoginStreak = StreakModel.shared.streak
        return LocalStoreExport(
            gold: local.wallet.balance,
            boxes: local.boxes,
            pity: local.pity.sinceRare,
            firstPurchaseDone: local.firstPurchaseDone,
            items: local.cabinet.items,
            cosmetics: Array(pass.owned.union(AvatarModel.shared.owned)).sorted(),
            passClaims: Array(pass.claimed).sorted(),
            premiumSeason: premium,
            levelGoldPaid: UserDefaults.standard.integer(forKey: "ledger.level.goldPaid"),
            levelCards: UserDefaults.standard.stringArray(forKey: "ledger.cards.levelGranted") ?? [],
            refunded: Array(pass.refunded ?? []).sorted(),
            streak: streak.count,
            streakBest: streak.best,
            streakOpenedToday: StreakModel.shared.openedToday)
    }
}
