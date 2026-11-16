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

    /// At most one interstitial per real week, whatever the game-week policy allows.
    private var weeklyInterstitialDue: Bool {
        guard let last = UserDefaults.standard.object(forKey: Self.lastInterstitialKey) as? Date else { return true }
        return Date().timeIntervalSince(last) >= Self.interstitialInterval
    }

    private(set) var isShowing = false
    /// Bumped when a free money pack is used, so screens that show the count left refresh.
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
            let personalised: Bool = await provider.gatherConsent()
            await provider.start(nonPersonalised: AdPolicy.requestNonPersonalised(consentGranted: personalised))
        }
        readyTask = t
        await t.value
    }

    private func rewardedFinished() async -> Bool {
        isShowing = true
        defer { isShowing = false }
        await ensureReady()
        let earned: Bool = await provider.showRewarded()
        if !earned { ledger.noteDeclined(now: Date()); store() }
        return earned
    }

    @discardableResult
    func weekReportContinued(reportWeek: Int, m4Done: Bool, blockingInboxOpen: Bool) async -> Bool {
        let c = AdPolicy.Context(reportWeek: reportWeek, m4Done: m4Done, blockingInboxOpen: blockingInboxOpen, now: Date(), entitlements: entitlements.effective)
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

    func doubleOffer(_ game: GameStore) -> Double? {
        guard available, !isShowing, let e = game.engine else { return nil }
        let s: GameState = e.state
        let grant: Double = AdRewards.grantCash(s, doubledThrough: ledger.doubledGrantWeek)
        guard AdPolicy.canOfferRewardedDouble(week: s.week, grantCashThisWeek: grant, entitlements: entitlements.effective, now: Date(),
                                              decisionOpen: game.blockingMessageID != nil, ledger) else { return nil }
        let extra: Double = AdRewards.doubleExtra(s, currency: e.homeCurrency, doubledThrough: ledger.doubledGrantWeek)
        return extra > 0 ? extra : nil
    }

    @discardableResult
    func watchForDouble(_ game: GameStore) async -> Double {
        guard doubleOffer(game) != nil, await rewardedFinished(), let e = game.engine else { return 0 }
        let week: Int = e.state.week
        let cur = e.homeCurrency
        let through: Int? = ledger.doubledGrantWeek
        let paid: Double = game.act { (eng: inout GameEngine) -> Double in
            var amount: Double = 0
            eng.update { s, _, _ in amount = AdRewards.payDouble(&s, currency: cur, doubledThrough: through) }
            return amount
        } ?? 0
        if paid > 0 { AdPolicy.recordDouble(week: week, now: Date(), &ledger); ledger.doubledGrantWeek = week; store() }
        return paid
    }

    var canOfferSeasonBonus: Bool { available && !isShowing && !entitlements.effective.isAdFree(now: Date()) && SeasonModel.shared.adBonusAvailable }

    @discardableResult
    func watchForSeasonBonus() async -> Int {
        guard canOfferSeasonBonus, await rewardedFinished() else { return 0 }
        return SeasonModel.shared.grantAdBonus()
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

    /// Rewarded ad for gold from the floating button. Shown to every player who taps it; the server pays and caps it.
    @discardableResult
    func watchForGold() async -> Bool {
        guard available, !isShowing else { return false }
        return await rewardedFinished()
    }

    var freeMoneyLeft: Int { AdPolicy.freeMoneyLeft(now: TrustedClock.now(), ledger) }

    /// The free pack tile is shown only when an ad network can serve it (ad-free players claim without one).
    var showsFreePack: Bool { available || entitlements.effective.isAdFree(now: Date()) }

    var canOfferFreeMoney: Bool {
        let adFree: Bool = entitlements.effective.isAdFree(now: Date())
        return !isShowing && (adFree || available) && AdPolicy.canOfferFreeMoney(entitlements: entitlements.effective, now: TrustedClock.now(), ledger)
    }

    /// Shows the rewarded ad (not to ad-free players) and counts one free pack against today's cap. True when the pack may be paid.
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
