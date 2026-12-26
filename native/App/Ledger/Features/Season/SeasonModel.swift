import SwiftUI
import GameCore
import Simulation

@MainActor
final class SeasonModel: ObservableObject {
    static let shared = SeasonModel()
    private static let key = "ledger.seasonPass"
    private static let premiumKey = "ledger.seasonPremium"

    @Published private(set) var pass: SeasonPass
    @Published private(set) var premiumSeason: Int?
    @Published private(set) var settledNote: String?
    @Published private(set) var serverPremium: Bool?
    @Published private(set) var refusal: SeasonRefusal?
    @Published private var stagedDay: Int?
    var plus: Bool? { didSet { if plus != oldValue { refreshSeason() } } }

    private init() {
        let today: Int = SeasonCatalog.today()
        var loaded: SeasonPass?
        if let data = UserDefaults.standard.data(forKey: Self.key) { loaded = try? JSONDecoder().decode(SeasonPass.self, from: data) }
        var p: SeasonPass = loaded ?? SeasonPass(today: today)
        p.observe(ProfileStore.current, today: today)
        pass = p
        premiumSeason = UserDefaults.standard.object(forKey: Self.premiumKey) as? Int
        persist()
        watchCalendar()
    }

    private func watchCalendar() {
        let names: [Notification.Name] = [UIApplication.didBecomeActiveNotification, UIApplication.significantTimeChangeNotification,
                                          .NSSystemClockDidChange, .NSSystemTimeZoneDidChange, .NSCalendarDayChanged]
        for name in names {
            Task { @MainActor [weak self] in
                for await _ in NotificationCenter.default.notifications(named: name) { self?.refreshSeason() }
            }
        }
        Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(30))
                self?.refreshSeason()
            }
        }
    }

    func premiumOpen(plus: Bool, founder: Bool = false) -> Bool {
        plus || premiumSeason == pass.season || (founder && PlanPerks.founderPassOpen(season: pass.seasonNumber))
    }

    func premiumClaimable(plus: Bool, founder: Bool = false) -> Bool {
        premiumOpen(plus: plus, founder: founder) && !(StoreSession.shared.isServerBacked && serverPremium == false)
    }

    func premiumWaiting(plus: Bool, founder: Bool = false) -> Bool {
        premiumOpen(plus: plus, founder: founder) && !premiumClaimable(plus: plus, founder: founder)
    }

    func unlockPremium() {
        refreshSeason()
        premiumSeason = pass.season
        UserDefaults.standard.set(pass.season, forKey: Self.premiumKey)
    }

    func unlockTiers(_ count: Int) {
        guard !StoreSession.shared.isServerBacked else { return }
        refreshSeason()
        var p: SeasonPass = pass
        p.buyTiers(count)
        if p != pass { pass = p; persist() }
    }

    var today: Int { stagedDay ?? SeasonCatalog.today() }

    func stage(tiers: Int, premium: Bool, daysLeft: Int? = nil) {
        stagedDay = daysLeft.map { pass.endDay - $0 }
        var p: SeasonPass = pass
        p.earned = tiers * SeasonPass.xpPerTier + 40
        p.claimed = []
        if p != pass { pass = p; persist() }
        if premium { unlockPremium() } else {
            premiumSeason = nil
            UserDefaults.standard.removeObject(forKey: Self.premiumKey)
        }
    }

    func observe(_ state: GameState) {
        var p: SeasonPass = pass
        p.observe(ProfileStore.current, today: today)
        commit(p)
    }

    var owedXP: Int { waiting.isEmpty ? pass.owedXP : 0 }

    func settle(xp: Int) {
        var p: SeasonPass = pass
        p.settle(xp: xp)
        if p != pass { pass = p; persist() }
    }

    func refundRetired() -> Int {
        var p: SeasonPass = pass
        let gold: Int = p.refundRetired(alsoOwned: AvatarModel.shared.owned)
        if p != pass { pass = p; persist() }
        return gold
    }

    func refreshSeason() {
        var p: SeasonPass = pass
        p.observe(ProfileStore.current, today: today)
        commit(p)
    }

    func claim(_ track: SeasonPass.Track, tier: Int, isPlus: Bool) -> SeasonPass.ClaimResult {
        refreshSeason()
        if AccountGate.shared.stops(.claimGold) { return .noReward }
        guard StoreSession.shared.canSpend else { StoreSession.shared.problem = StoreError.offline.errorDescription; return .noReward }
        var p: SeasonPass = pass
        let r: SeasonPass.ClaimResult = p.claim(track, tier: tier, isPlus: isPlus, today: today)
        if case .claimed(let reward) = r { pass = p; persist(); forward(reward, track: track, tier: tier) }
        return r
    }

    func claimAll(isPlus: Bool) -> [SeasonReward] {
        refreshSeason()
        if AccountGate.shared.stops(.claimGold) { return [] }
        guard StoreSession.shared.canSpend else { StoreSession.shared.problem = StoreError.offline.errorDescription; return [] }
        var p: SeasonPass = pass
        let got: [SeasonReward] = p.claimAll(isPlus: isPlus, today: today)
        if !got.isEmpty {
            pass = p
            persist()
            got.forEach { (r: SeasonReward) in forward(r, track: r.premium ? .premium : .free, tier: r.tier) }
        }
        return got
    }

    private var waiting: Set<String> = []
    private var bonusBefore: Int?

    func claimBonus(premium: Bool) -> SeasonBonusTrack.Prize? {
        refreshSeason()
        if AccountGate.shared.stops(.claimGold) { return nil }
        guard StoreSession.shared.canSpend else { StoreSession.shared.problem = StoreError.offline.errorDescription; return nil }
        var p: SeasonPass = pass
        let before: Int = p.bonusClaimedSteps
        guard let prize = p.claimBonus(premium: premium, today: today) else { return nil }
        pass = p
        persist()
        if StoreSession.shared.isServerBacked { bonusBefore = bonusBefore ?? before }
        StoreSession.shared.receiveSeasonBonus(prize, after: before, through: p.bonusClaimedSteps, premium: premium)
        return prize
    }

    func serverBonusDone(claimed: Int?, why: String? = nil) {
        let before: Int? = bonusBefore
        bonusBefore = nil
        if let why { refusal = SeasonRefusal(text: why) }
        var p: SeasonPass = pass
        if let claimed { p.matchBonusClaimed(server: claimed, replace: true) }
        else if why != nil, let before { p.matchBonusClaimed(server: before, replace: true) }
        if p != pass { pass = p; persist() }
    }

    private func commit(_ next: SeasonPass) {
        var p: SeasonPass = next
        if let ended = p.settlement, let plus {
            let rewards: [SeasonPass.SettledReward] = p.takeSettlement(premium: plus || premiumSeason == ended.season - 1, today: today)
            if !StoreSession.shared.isServerBacked { rewards.forEach { (r: SeasonPass.SettledReward) in StoreSession.shared.receiveSeason(r.reward, track: r.track, tier: r.tier, season: ended.season) } }
            settledNote = SeasonPass.settledNote(rewards) ?? settledNote
        }
        if p != pass { pass = p; persist() }
    }

    private static func claimKey(_ track: SeasonPass.Track, _ tier: Int) -> String { track.rawValue + String(tier) }

    private func forward(_ r: SeasonReward, track: SeasonPass.Track, tier: Int) {
        if StoreSession.shared.isServerBacked { waiting.insert(Self.claimKey(track, tier)) }
        StoreSession.shared.receiveSeason(r, track: track, tier: tier)
    }

    func serverClaimDone(_ track: SeasonPass.Track, tier: Int, kept: Bool, paid: Bool, why: String? = nil) {
        let key: String = Self.claimKey(track, tier)
        waiting.remove(key)
        guard !paid else { return }
        if !kept, let why { refusal = SeasonRefusal(text: why) }
        var p: SeasonPass = pass
        p.revoke(track, tier: tier)
        if kept { p.claimed.insert(key) }
        if p != pass { pass = p; persist() }
    }

    func syncServer(_ info: ServerStoreInfo, replace: Bool) {
        var p: SeasonPass = pass
        p.observe(ProfileStore.current, today: today)
        p.follow(serverSeason: info.season)
        if info.season == p.seasonNumber {
            serverPremium = info.premium
            let server: Set<String> = Set(info.passClaims)
            p.claimed = replace ? server.union(waiting) : p.claimed.union(server)
            p.matchBoughtTiers(server: info.passBonusTiers, replace: replace)
            if let bonus = info.passBonusClaimed { p.matchBonusClaimed(server: bonus, replace: replace && bonusBefore == nil) }
            p.observe(ProfileStore.current, today: today)
            if info.premium, premiumSeason != p.season {
                premiumSeason = p.season
                UserDefaults.standard.set(p.season, forKey: Self.premiumKey)
            } else if !info.premium, replace, premiumSeason == p.season {
                premiumSeason = nil
                UserDefaults.standard.removeObject(forKey: Self.premiumKey)
            }
        }
        p.owned.formUnion(info.cosmetics.filter { (id: String) -> Bool in SeasonRewards.item(id) != nil })
        commit(p)
    }

    func grantOwned(_ id: String) {
        var p: SeasonPass = pass
        p.grantOwned(id)
        if p != pass { pass = p; persist() }
    }

    func part(with ids: Set<String>) {
        var p: SeasonPass = pass
        p.part(with: ids)
        if p != pass { pass = p; persist() }
    }

    func own(_ id: String) {
        var p: SeasonPass = pass
        p.own(id)
        if p != pass { pass = p; persist() }
    }

    func keep(_ results: [BoxResult]) {
        var p: SeasonPass = pass
        p.keep(results)
        if p != pass { pass = p; persist() }
    }

    func owns(_ id: String) -> Bool { pass.owns(id, level: AvatarModel.shared.bestLevel) }

    @discardableResult
    func equip(_ id: String, replacing: Bool = true) -> SeasonPass.EquipOutcome {
        var p: SeasonPass = pass
        let out: SeasonPass.EquipOutcome = p.equip(id, replacing: replacing, level: AvatarModel.shared.bestLevel)
        if p != pass { pass = p; persist() }
        return out
    }

    func activate(save: String) {
        var p: SeasonPass = pass
        p.activate(save: save)
        if p != pass { pass = p; persist() }
    }

    func succeed(save old: String, with new: String) {
        var p: SeasonPass = pass
        p.succeed(save: old, with: new)
        if p != pass { pass = p; persist() }
    }

    func unequip(_ kind: SeasonReward.Kind) {
        var p: SeasonPass = pass
        p.unequip(kind)
        if p != pass { pass = p; persist() }
    }

    @discardableResult
    func equipProfileCard(_ itemID: String?, replacing: Bool = true) -> SeasonPass.EquipOutcome {
        var p: SeasonPass = pass
        let out: SeasonPass.EquipOutcome = p.equipProfileCard(itemID, replacing: replacing)
        if p != pass { pass = p; persist() }
        return out
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(pass) { UserDefaults.standard.set(data, forKey: Self.key) }
    }
}

struct SeasonRefusal: Equatable {
    let id = UUID()
    let text: String
}
