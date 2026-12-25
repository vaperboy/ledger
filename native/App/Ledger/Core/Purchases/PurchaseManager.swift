import Countries
import Foundation
import Observation
import StoreKit
import SwiftUI
import Simulation

struct PurchaseSummary: Identifiable, Equatable {
    let id = UUID()
    var title: String
    var rows: [Row]
    var total: String
    var reference: String
    var gold: Int

    struct Row: Equatable {
        var name: String
        var value: String
    }
}

struct PurchaseNotice: Identifiable, Equatable {
    enum Kind: Equatable { case success, info, failure }
    let id = UUID()
    var kind: Kind
    var title: String
    var lines: [String]
    var retry: PurchaseItem? = nil
    var paid = false
}

enum StorePlan: String, Identifiable, CaseIterable {
    case plus, pro, founder
    var id: String { rawValue }
}

enum PurchasePageRequest: Identifiable, Hashable {
    case plan(StorePlan)
    case item(PurchaseItem)

    var id: Int { hashValue }

    static func of(_ item: PurchaseItem) -> PurchasePageRequest {
        switch item {
        case .plan(let product): return .plan(product == .pro || product == .proYearly ? .pro : product == .founder ? .founder : .plus)
        default: return .item(item)
        }
    }
}

enum PurchasePageRule {
    static func rootShows(covers: Int) -> Bool { covers == 0 }
    static func hostTakesResults(pagesUp: Int) -> Bool { pagesUp == 0 }
}

@MainActor @Observable
final class PurchaseManager {
    private(set) var products: [String: Product] = [:]
    private(set) var catalogLoaded = false
    private(set) var catalogError: String?
    private(set) var trialEligible = false
    private(set) var inFlight: PurchaseItem?
    private(set) var restoring = false
    var notice: PurchaseNotice?
    var receiptShown: PurchaseSummary?
    private(set) var priceVersion = 0
    var page: PurchasePageRequest?
    var covers = 0
    private(set) var pagesUp = 0
    var linkDue = false

    @ObservationIgnored var purchaseAction: PurchaseAction?
    @ObservationIgnored private let entitlements: Entitlements
    @ObservationIgnored private var updates: Task<Void, Never>?
    @ObservationIgnored private var storeAnswered = false
    @ObservationIgnored private var perkGold = 0
    @ObservationIgnored private var reportedPlans: Set<String> = []

    init(entitlements: Entitlements) {
        self.entitlements = entitlements
        entitlements.onExpiry = { [weak self] in await self?.refreshEntitlements() }
    }

    var isBusy: Bool { inFlight != nil || restoring }

    func price(_ item: PurchaseItem) -> String? { products[PurchaseCatalog.productID(item)]?.displayPrice }

    func isAvailable(_ item: PurchaseItem) -> Bool { products[PurchaseCatalog.productID(item)] != nil }

    var yearlySaving: String {
        guard let m = products[LedgerProduct.plusMonthly.rawValue]?.price, let y = products[LedgerProduct.plusYearly.rawValue]?.price, m > 0 else { return "" }
        let saved: Double = (1 - NSDecimalNumber(decimal: y / (m * 12)).doubleValue) * 100
        return saved >= 1 ? "Save \(Figures.percentPoints(saved, decimals: 0))" : ""
    }

    func trialLength(_ p: LedgerProduct) -> String? {
        guard let offer = products[p.rawValue]?.subscription?.introductoryOffer, offer.paymentMode == .freeTrial else { return nil }
        let n: Int = offer.period.value
        let unit: String
        switch offer.period.unit {
        case .day: unit = "day"
        case .week: unit = "week"
        case .month: unit = "month"
        case .year: unit = "year"
        @unknown default: unit = "period"
        }
        return n == 1 ? "1 \(unit)" : "\(n) \(unit)s"
    }

    func start() {
        StoreSession.shared.accountArrived = { [weak self] in Task { await StoreGate.refreshStorefront(); await self?.refreshEntitlements() } }
        if updates == nil {
            updates = Task { [weak self] in
                for await result in StoreKit.Transaction.updates { await self?.handle(result, interactive: false) }
            }
        }
        Task {
            await StoreGate.refreshStorefront()
            await loadProducts()
            await drainUnfinished()
            await refreshEntitlements()
        }
    }

    func loadProducts() async {
        defer { priceVersion += 1 }
        do {
            let list: [Product] = try await Product.products(for: PurchaseCatalog.allProductIDs)
            var map: [String: Product] = [:]
            for p in list { map[p.id] = p }
            products = map
            storeAnswered = true
            catalogLoaded = true
            catalogError = list.isEmpty ? "Purchases are not available in this build." : nil
            if let sub = map[LedgerProduct.plusYearly.rawValue]?.subscription { trialEligible = await sub.isEligibleForIntroOffer }
        } catch {
            catalogLoaded = true
            catalogError = "The store could not be reached."
        }
    }

    func pageAppeared() { pagesUp += 1 }
    func pageGone() { pagesUp = max(0, pagesUp - 1) }

    func request(_ item: PurchaseItem) {
        guard canStart(item) else { return }
        notice = nil
        page = PurchasePageRequest.of(item)
    }

    func confirm(_ item: PurchaseItem) {
        guard canStart(item) else { return }
        Task { await buy(item) }
    }

    private func canStart(_ item: PurchaseItem) -> Bool {
        guard !isBusy else { return false }
        if AccountGate.shared.stops(item.playAction) { return false }
        if item == .starterPack, StoreSession.shared.state.starterPackBought == true {
            notice = PurchaseNotice(kind: .info, title: "Already yours", lines: ["The Starter pack is once per player and this account already has it."])
            return false
        }
        guard let product = products[PurchaseCatalog.productID(item)] else {
            notice = PurchaseNotice(kind: .failure, title: "Not available", lines: [catalogError ?? "This is not available right now. Try again later."])
            return false
        }
        if PurchaseCatalog.isConsumable(item), StoreSession.shared.isServerBacked, !StoreSession.shared.canSpend {
            notice = PurchaseNotice(kind: .info, title: "Connect first", lines: ["Gold and the Season Pass are kept on your account. Connect to the internet, then try again."])
            Task { await StoreSession.shared.load() }
            return false
        }
        return true
    }

    func request(_ item: PurchaseItem, leaving close: (() -> Void)?) {
        guard let close else { request(item); return }
        close()
        StorePurchase.afterPopup { [weak self] in self?.request(item) }
    }

    func buy(_ item: PurchaseItem) async {
        guard !isBusy, !AccountGate.shared.stops(item.playAction) else { return }
        guard let product = products[PurchaseCatalog.productID(item)] else {
            notice = PurchaseNotice(kind: .failure, title: "Not available", lines: ["This is not available right now. Try again later."])
            return
        }
        inFlight = item
        defer { inFlight = nil }
        let sold: [String: AnalyticsValue] = ["product": .text(product.id)]
        Analytics.shared.track(.purchaseStart, sold)
        var options: Set<Product.PurchaseOption> = []
        if let token = await StoreSession.shared.accountToken() { options.insert(.appAccountToken(token)) }
        do {
            let result: Product.PurchaseResult
            if let purchaseAction {
                result = try await purchaseAction(product, options: options)
            } else {
                result = try await product.purchase(options: options)
            }
            switch result {
            case .success(let verification):
                if case .verified = verification { Analytics.shared.track(.purchaseDone, sold) }
                await handle(verification, interactive: true)
            case .pending:
                notice = PurchaseNotice(kind: .info, title: "Waiting for approval",
                                        lines: ["The purchase is waiting for approval. It is added the moment it is approved, nothing is lost."])
            case .userCancelled:
                Analytics.shared.track(.purchaseFail, sold.merging(["reason": .text("cancelled")]) { (a: AnalyticsValue, _: AnalyticsValue) -> AnalyticsValue in a })
            @unknown default:
                Analytics.shared.track(.purchaseFail, sold)
                notice = Self.failure("The purchase did not go through. Try again.", retry: item)
            }
        } catch StoreKitError.userCancelled {
        } catch {
            Analytics.shared.track(.purchaseFail, sold)
            notice = Self.failure(Self.describe(error), retry: item)
        }
    }

    func restore() async {
        guard !isBusy else { return }
        restoring = true
        defer { restoring = false }
        do {
            try await AppStore.sync()
            storeAnswered = true
            await drainUnfinished()
            await refreshEntitlements()
            if entitlements.hasStorePurchase {
                notice = PurchaseNotice(kind: .success, title: "Purchases restored", lines: ["Your Magnate purchases are active again on this device."])
            } else {
                notice = PurchaseNotice(kind: .info, title: "Nothing to restore",
                                        lines: ["No earlier purchases were found for this Apple ID.", "Gold packs are used up when bought and cannot be restored."])
            }
        } catch StoreKitError.userCancelled {
        } catch {
            notice = Self.failure("Restore did not work. Try again.")
        }
    }

    func refreshEntitlements() async {
        var owned: Set<LedgerProduct> = []
        var receipts: [LedgerProduct: PurchaseReceipt] = [:]
        var plusEnd: Date?
        for await result in StoreKit.Transaction.currentEntitlements {
            guard case .verified(let t) = result, t.revocationDate == nil, let p = LedgerProduct(rawValue: t.productID) else { continue }
            owned.insert(p)
            receipts[p] = PurchaseReceipt(transactionID: String(t.id), originalID: String(t.originalID), jws: result.jwsRepresentation)
            if p.isPlus, let end = t.expirationDate { plusEnd = max(plusEnd ?? end, end) }
        }
        let fresh = EntitlementSnapshot(owned: owned, plusExpires: plusEnd, plusGraceUntil: await graceEnd())
        entitlements.apply(fresh, storeAnswered: storeAnswered)
        SeasonModel.shared.plus = entitlements.hasPlusPerks
        if entitlements.hasPlusPerks, let piece = SupporterClub.current() { SeasonModel.shared.grantOwned(piece.item.id) }
        await grantPerks(owned, receipts: receipts)
    }

    private func grantPerks(_ owned: Set<LedgerProduct>, receipts: [LedgerProduct: PurchaseReceipt]) async {
        let account: UUID? = await StoreSession.shared.accountToken()
        var gold: Int = 0
        let season: Int = SeasonModel.shared.pass.seasonNumber
        for p in owned {
            PlanPerks.cosmetics(for: p).forEach { SeasonModel.shared.grantOwned($0) }
            if StoreSession.shared.isServerBacked {
                guard let account, let receipt = receipts[p] else { continue }
                let sent: String = Self.deliveryKey(account: account, receipt: receipt)
                guard reportedPlans.insert(sent).inserted else { continue }
                guard let r = await StoreSession.shared.deliver(.plan(p), receipt: receipt) else { reportedPlans.remove(sent); continue }
                if r.delivered { gold += r.gold }
                if r.passTiers > 0 { SeasonModel.shared.unlockTiers(r.passTiers) }
                continue
            }
            guard let perk = PlanPerk.perk(for: p) else { continue }
            let key: String = perk.claimID(season: season)
            let perkReceipt = PurchaseReceipt(transactionID: key, originalID: key, jws: "")
            if let r = await StoreSession.shared.deliver(.perk(perk), receipt: perkReceipt), r.delivered { gold += r.gold }
            if perk == .founder, PlanPerks.founderPassOpen(season: season) {
                let pass: PlanPerk = .founderPass
                let passKey: String = pass.claimID(season: season)
                if let r = await StoreSession.shared.deliver(.perk(pass), receipt: PurchaseReceipt(transactionID: passKey, originalID: passKey, jws: "")), r.delivered {
                    SeasonModel.shared.unlockTiers(GoldPrices.founderPassTiers)
                }
            }
        }
        if gold > 0 {
            perkGold += gold
            notice = PurchaseNotice(kind: .success, title: "Gold added", lines: [StoreText.gold(gold) + " added to your wallet."])
        }
    }

    static func deliveryKey(account: UUID, receipt: PurchaseReceipt) -> String { account.uuidString + "|" + receipt.transactionID }

    private func takePerkGold() -> Int {
        defer { perkGold = 0 }
        return perkGold
    }

    private func drainUnfinished() async {
        for await result in StoreKit.Transaction.unfinished { await handle(result, interactive: false) }
    }

    private func graceEnd() async -> Date? {
        guard let sub = (products[LedgerProduct.plusYearly.rawValue] ?? products[LedgerProduct.plusMonthly.rawValue])?.subscription, let statuses = try? await sub.status else { return nil }
        for st in statuses {
            if case .verified(let t) = st.transaction, t.revocationDate == nil, LedgerProduct(rawValue: t.productID)?.isPlus == true,
               case .verified(let renewal) = st.renewalInfo, let end = Self.graceEnd(state: st.state, expires: renewal.gracePeriodExpirationDate) {
                return end
            }
        }
        return nil
    }

    nonisolated static func graceEnd(state: StoreKit.Product.SubscriptionInfo.RenewalState, expires: Date?) -> Date? {
        state == .inGracePeriod ? expires : nil
    }

    private func handle(_ result: VerificationResult<StoreKit.Transaction>, interactive: Bool) async {
        guard case .verified(let transaction) = result else {
            if interactive {
                notice = Self.failure("The App Store could not verify this purchase, so nothing was added. If you were charged, use Restore purchases or contact Apple support.")
            }
            return
        }
        guard let item = PurchaseCatalog.item(forProductID: transaction.productID) else { return }
        storeAnswered = true
        let transactionID: String = String(transaction.id)
        let signed = PurchaseReceipt(transactionID: transactionID, originalID: String(transaction.originalID), jws: result.jwsRepresentation)
        switch item {
        case .plan:
            if transaction.revocationDate != nil, await StoreSession.shared.accountToken() != nil { await StoreSession.shared.revoke(signed) }
            await transaction.finish()
            await refreshEntitlements()
            await StoreSession.shared.load()
            let granted: Int = takePerkGold()
            if interactive && transaction.revocationDate == nil { receiptShown = receipt(item, transactionID: transactionID, gold: granted) }
        case .perk:
            return
        case .goldPack, .starterPack, .seasonBundle, .seasonLevels:
            if transaction.revocationDate != nil {
                guard await StoreSession.shared.revoke(signed) else { return }
                await transaction.finish()
                return
            }
            guard let delivery = await StoreSession.shared.deliver(item, receipt: signed) else {
                if StoreSession.shared.problem == StoreWireText.wrongAccount {
                    tellWrongAccountOnce(transactionID)
                    return
                }
                if StoreSession.shared.problem == StoreWireText.testPurchase {
                    if interactive { notice = Self.failure(StoreWireText.testPurchase) }
                    await transaction.finish()
                    return
                }
                notice = Self.pending
                return
            }
            if !delivery.delivered, item == .starterPack, StoreSession.shared.state.starterPackBought == true, interactive {
                notice = PurchaseNotice(kind: .info, title: "Already yours", lines: ["The Starter Pack is once per player and this account already has it. If you were charged twice, ask Apple for a refund."])
            }
            if delivery.delivered {
                if item == .seasonBundle || item == .seasonLevels { SeasonModel.shared.unlockPremium() }
                if item == .seasonLevels { SeasonModel.shared.unlockTiers(delivery.passTiers > 0 ? delivery.passTiers : GoldStore.seasonLevels.tiers) }
                receiptShown = receipt(item, transactionID: transactionID, gold: delivery.gold)
            }
            await transaction.finish()
        }
    }

    private func tellWrongAccountOnce(_ transactionID: String) {
        let key = "ledger.wrongAccountShown"
        let shown: [String] = UserDefaults.standard.stringArray(forKey: key) ?? []
        guard !shown.contains(transactionID) else { return }
        UserDefaults.standard.set(shown + [transactionID], forKey: key)
        notice = PurchaseNotice(kind: .info, title: "Another account", lines: [StoreWireText.wrongAccount])
    }

    private func receipt(_ item: PurchaseItem, transactionID: String, gold: Int) -> PurchaseSummary {
        let product: Product? = products[PurchaseCatalog.productID(item)]
        var title = "Purchase"
        var rows: [PurchaseSummary.Row] = []
        switch item {
        case .plan:
            title = product?.displayName ?? "Your plan"
            rows.append(.init(name: title, value: "Active"))
            if gold > 0 { rows.append(.init(name: "Gold", value: StoreText.gold(gold))) }
            if AccountGate.shared.isGuest() { rows.append(.init(name: "Gold and pass rewards", value: "Added when you make an account")) }
        case .goldPack:
            title = "Gold pack"
            rows.append(.init(name: product?.displayName ?? title, value: StoreText.gold(gold)))
        case .starterPack:
            title = "Starter Pack"
            rows.append(.init(name: "Gold", value: StoreText.gold(gold)))
            if let look = GoldCosmetics.cosmetic(PlanPerks.starterLook) { rows.append(.init(name: "Look", value: look.item.title)) }
        case .seasonBundle:
            title = "Season Pass"
            rows.append(.init(name: "Premium track", value: "Season \(SeasonModel.shared.pass.seasonNumber)"))
            rows.append(.init(name: "Gold", value: StoreText.gold(gold)))
            rows.append(.init(name: "Boxes", value: StorePurchase.boxText(GoldStore.seasonBundle)))
        case .seasonLevels:
            title = GoldStore.seasonLevels.name
            rows.append(.init(name: "Premium track", value: "\(GoldStore.seasonLevels.tiers) steps open"))
            rows.append(.init(name: "Gold", value: StoreText.gold(gold)))
            rows.append(.init(name: "Boxes", value: StorePurchase.boxText(GoldStore.seasonLevels)))
        case .perk:
            break
        }
        return PurchaseSummary(title: title, rows: rows, total: product?.displayPrice ?? "", reference: transactionID, gold: gold)
    }

    static let pending = PurchaseNotice(kind: .info, title: "Purchase pending",
                                        lines: ["Your payment went through. The purchase could not be added just yet; it is added the next time the app opens."], paid: true)

    private static func failure(_ line: String, retry: PurchaseItem? = nil) -> PurchaseNotice {
        PurchaseNotice(kind: .failure, title: "Payment did not go through", lines: [line], retry: retry)
    }

    private static func describe(_ error: Error) -> String {
        if let e = error as? StoreKitError {
            switch e {
            case .networkError: return "Could not reach the App Store. Check your connection and try again."
            case .notAvailableInStorefront: return "This is not available in your country."
            default: break
            }
        }
        if let e = error as? Product.PurchaseError, case .purchaseNotAllowed = e { return "Purchases are turned off on this device." }
        return "The purchase did not go through. Try again."
    }
}
