import Foundation
import Observation
import GameCore
import Simulation

@MainActor @Observable
final class AdCoordinator {
    @ObservationIgnored private let provider: AdProvider
    @ObservationIgnored private let entitlements: Entitlements
    @ObservationIgnored private var ledger: AdLedger
    @ObservationIgnored private var readyTask: Task<Void, Never>?
    private static let ledgerKey = "ledger.adLedger"
    private static let lastInterstitialKey = "ledger.ads.lastInterstitialShown"
    private static let interstitialInterval: TimeInterval = 7 * 24 * 3600
    static let missedLine = "The ad did not load or finish. Nothing was given."

    private var weeklyInterstitialDue: Bool {
        guard let last = UserDefaults.standard.object(forKey: Self.lastInterstitialKey) as? Date else { return true }
        return Date().timeIntervalSince(last) >= Self.interstitialInterval
    }

    private(set) var isShowing = false
    private(set) var freeMoneyUsed = 0

    init(entitlements: Entitlements, provider: AdProvider? = nil) {
        self.entitlements = entitlements
        self.provider = provider ?? AdProviders.make()
        if let d = UserDefaults.standard.data(forKey: Self.ledgerKey), let l = try? JSONDecoder().decode(AdLedger.self, from: d) { ledger = l } else { ledger = AdLedger() }
        ledger.beginSession(now: Date())
        store()
    }

    var available: Bool { provider.isAvailable }

    func resetForNewSave() { ledger.resetForNewSave(); store() }

    private func store() {
        if let d = try? JSONEncoder().encode(ledger) { UserDefaults.standard.set(d, forKey: Self.ledgerKey) }
    }

    private func ensureReady() async {
        if let t = readyTask { await t.value; return }
        let t: Task<Void, Never> = Task { @MainActor in
            _ = await provider.gatherConsent()
            await provider.start(nonPersonalised: AdPolicy.requestNonPersonalised(consentGranted: false))
        }
        readyTask = t
        await t.value
    }

    private func rewardedFinished(verification: AdVerification? = nil) async -> Bool {
        isShowing = true
        defer { isShowing = false }
        await ensureReady()
        let result: AdResult = await provider.showRewarded(verification: verification)
        if result == .closedEarly { ledger.noteDeclined(now: Date()); store() }
        return result == .earned
    }

    @discardableResult
    func weekReportContinued(reportWeek: Int, m4Done: Bool, seriousEventOpen: Bool) async -> Bool {
        let c = AdPolicy.Context(reportWeek: reportWeek, m4Done: m4Done, seriousEventOpen: seriousEventOpen, now: Date(), entitlements: entitlements.effective)
        var l = ledger
        guard available, !isShowing, weeklyInterstitialDue else { return false }
        let should: Bool = AdPolicy.reportContinued(c, &l)
        ledger = l; store()
        guard should else { return false }
        isShowing = true
        defer { isShowing = false }
        await ensureReady()
        let shown: Bool = await provider.showInterstitial()
        if shown { UserDefaults.standard.set(Date(), forKey: Self.lastInterstitialKey) } else { ledger.refundInterstitial(); store() }
        return shown
    }

    var doubleIsFree: Bool { entitlements.effective.hasPlusPerks(now: Date()) }

    private var realWeek: Int { FriendRace.week(ofDay: GameStore.calendarDay()) }

    func doubleOffer(_ game: GameStore) -> Double? {
        guard !isShowing, let e = game.engine else { return nil }
        let s: GameState = e.state
        let grant: Double = AdRewards.grantCash(s, doubledThrough: ledger.doubledGrantWeek)
        let decisionOpen: Bool = game.engine?.hasOpenSeriousEvent == true
        let allowed: Bool = doubleIsFree
            ? AdPolicy.canUsePlanDouble(realWeek: realWeek, grantCashThisWeek: grant, entitlements: entitlements.effective, now: Date(), decisionOpen: decisionOpen, ledger)
            : available && AdPolicy.canOfferRewardedDouble(week: s.week, grantCashThisWeek: grant, entitlements: entitlements.effective, now: Date(),
                                                           decisionOpen: decisionOpen, ledger)
        guard allowed else { return nil }
        let extra: Double = AdRewards.doubleExtra(s, currency: e.homeCurrency, doubledThrough: ledger.doubledGrantWeek)
        return extra > 0 ? extra : nil
    }

    @discardableResult
    func watchForDouble(_ game: GameStore) async -> Double {
        guard doubleOffer(game) != nil else { return 0 }
        let free: Bool = doubleIsFree
        if !free, !(await rewardedFinished()) { return 0 }
        guard let e = game.engine else { return 0 }
        let week: Int = e.state.week
        let cur = e.homeCurrency
        let through: Int? = ledger.doubledGrantWeek
        let paid: Double = game.act { (eng: inout GameEngine) -> Double in
            var amount: Double = 0
            eng.update { s, _, _ in amount = AdRewards.payDouble(&s, currency: cur, doubledThrough: through) }
            return amount
        } ?? 0
        if paid > 0 {
            if free { AdPolicy.recordPlanDouble(realWeek: realWeek, &ledger) } else { AdPolicy.recordDouble(week: week, now: Date(), &ledger) }
            ledger.doubledGrantWeek = week
            store()
        }
        return paid
    }

    var canOfferPass: Bool { available && AdPolicy.canOfferPass(entitlements: entitlements.effective, now: Date(), ledger) }

    @discardableResult
    func watchForPass() async -> Bool {
        guard canOfferPass, !isShowing, await rewardedFinished() else { return false }
        var l = ledger
        let e = AdPolicy.grantPass(entitlements.effective, now: Date(), &l)
        ledger = l; store()
        if let end = e.passExpires { entitlements.grantPass(until: end) }
        return true
    }

    @discardableResult
    func watchForGold(verification: AdVerification?) async -> Bool {
        guard available, !isShowing else { return false }
        return await rewardedFinished(verification: verification)
    }

    var freeMoneyLeft: Int { AdPolicy.freeMoneyLeft(now: TrustedClock.now(), ledger) }

    var showsFreePack: Bool { available || entitlements.effective.isAdFree(now: Date()) }

    var canOfferFreeMoney: Bool {
        let adFree: Bool = entitlements.effective.isAdFree(now: Date())
        return !isShowing && (adFree || available) && AdPolicy.canOfferFreeMoney(entitlements: entitlements.effective, now: TrustedClock.now(), ledger)
    }

    @discardableResult
    func watchForFreeMoney() async -> Bool {
        guard canOfferFreeMoney else { return false }
        if !entitlements.effective.isAdFree(now: Date()) {
            guard await rewardedFinished() else { return false }
        }
        var l = ledger
        AdPolicy.recordFreeMoney(now: TrustedClock.now(), &l)
        ledger = l; store()
        freeMoneyUsed += 1
        return true
    }
}
