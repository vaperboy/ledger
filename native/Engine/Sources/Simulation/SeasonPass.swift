import Foundation
import GameCore

public struct SeasonSettlement: Codable, Equatable, Sendable {
    public var season: Int
    public var keys: [String]

    public init(season: Int, keys: [String]) {
        self.season = season
        self.keys = keys
    }
}

public struct SeasonPass: Codable, Equatable, Sendable {

    public static let seasonDays = SeasonCatalog.days(months: SeasonCatalog.monthsPerSeason)
    public static let tierCount = 50
    public static let xpPerTier = 140
    public static let maxXP = tierCount * xpPerTier

    public var season: Int
    public var earned: Int
    public var carried: Int
    public var boughtTiers: Int
    public var owedXP: Int
    public var claimed: Set<String>
    public var owned: Set<String>
    public var equipped: [String: String]
    public var settlement: SeasonSettlement?
    public var activeSave: String?
    public var otherLooks: [String: [String: String]]?
    public var refunded: Set<String>?
    public var bonusClaimed: Int?

    public init(today: Int) {
        season = Self.seasonIndex(today: today)
        earned = 0; carried = 0; boughtTiers = 0; owedXP = 0
        claimed = []; owned = []; equipped = [:]
    }

    enum CodingKeys: String, CodingKey {
        case season, earned, carried, boughtTiers, owedXP, claimed, owned, equipped, settlement, activeSave, otherLooks, refunded, bonusClaimed
    }

    private struct Legacy: Decodable { var xp: Int? }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        season = try c.decodeIfPresent(Int.self, forKey: .season) ?? 0
        earned = try c.decodeIfPresent(Int.self, forKey: .earned) ?? 0
        let legacy: Int = c.contains(.carried) ? 0 : max(0, (try? Legacy(from: decoder))?.xp ?? 0)
        carried = try c.decodeIfPresent(Int.self, forKey: .carried) ?? legacy
        boughtTiers = try c.decodeIfPresent(Int.self, forKey: .boughtTiers) ?? 0
        owedXP = try c.decodeIfPresent(Int.self, forKey: .owedXP) ?? 0
        claimed = try c.decodeIfPresent(Set<String>.self, forKey: .claimed) ?? []
        owned = try c.decodeIfPresent(Set<String>.self, forKey: .owned) ?? []
        equipped = try c.decodeIfPresent([String: String].self, forKey: .equipped) ?? [:]
        settlement = try c.decodeIfPresent(SeasonSettlement.self, forKey: .settlement)
        activeSave = try c.decodeIfPresent(String.self, forKey: .activeSave)
        otherLooks = try c.decodeIfPresent([String: [String: String]].self, forKey: .otherLooks)
        refunded = try c.decodeIfPresent(Set<String>.self, forKey: .refunded)
        bonusClaimed = try c.decodeIfPresent(Int.self, forKey: .bonusClaimed)
    }

    public static func seasonIndex(today: Int) -> Int { (SeasonCatalog.number(onDay: today) ?? 1) - 1 }
    public var seasonNumber: Int { season + 1 }
    public var startDay: Int { SeasonCatalog.startDay(of: seasonNumber) ?? 0 }
    public var endDay: Int { startDay + Self.seasonDays }
    public func daysLeft(today: Int) -> Int { max(0, endDay - today) }
    public var seasonDef: SeasonDef? { SeasonCatalog.active(seasonNumber) }

    public func reward(_ track: Track, tier t: Int, today: Int = SeasonCatalog.today()) -> SeasonReward? { SeasonRewards.reward(track, tier: t, season: seasonNumber, today: today) }

    public func isCurrent(today: Int) -> Bool { Self.seasonIndex(today: today) == season }

    @discardableResult
    public mutating func rollover(today: Int) -> Bool {
        let idx: Int = Self.seasonIndex(today: today)
        guard idx > season else { return false }
        settlement = SeasonSettlement(season: seasonNumber, keys: earnedUnclaimed)
        restart(at: idx)
        return true
    }

    @discardableResult
    public mutating func follow(serverSeason number: Int) -> Bool {
        let idx: Int = max(0, number - 1)
        guard idx != season else { return false }
        settlement = idx > season ? SeasonSettlement(season: seasonNumber, keys: earnedUnclaimed) : nil
        restart(at: idx)
        return true
    }

    private mutating func restart(at idx: Int) {
        season = idx; earned = 0; carried = 0; boughtTiers = 0; claimed = []; bonusClaimed = nil
    }

    public var earnedUnclaimed: [String] {
        guard tier > 0 else { return [] }
        return (1...tier).flatMap { (t: Int) -> [String] in
            [Track.free, .premium].filter { (k: Track) -> Bool in reward(k, tier: t) != nil && !isClaimed(k, tier: t) }.map { (k: Track) -> String in Self.key(k, t) }
        }
    }

    public struct SettledReward: Equatable, Sendable {
        public var reward: SeasonReward
        public var track: Track
        public var tier: Int
    }

    public mutating func takeSettlement(premium: Bool, today: Int = SeasonCatalog.today()) -> [SettledReward] {
        guard let s = settlement else { return [] }
        settlement = nil
        return s.keys.compactMap { (key: String) -> SettledReward? in
            guard let track = Track(rawValue: String(key.prefix(1))), let t = Int(key.dropFirst()), track == .free || premium,
                  let r = SeasonRewards.reward(track, tier: t, season: s.season, today: today) else { return nil }
            owned.insert(r.id)
            return SettledReward(reward: r, track: track, tier: t)
        }
    }

    public func endingNote(today: Int, isPlus: Bool) -> String? {
        let left: Int = daysLeft(today: today)
        guard left <= 7 else { return nil }
        let open: Int = claimableCount(isPlus: isPlus)
        let when: String = left <= 1 ? "tomorrow" : "in \(left) days"
        if open > 0 { return "\(open) \(open == 1 ? "reward is" : "rewards are") waiting. The season ends \(when); anything you have earned but not claimed is added to your account then." }
        if isComplete { return nil }
        return "The season ends \(when). You are at tier \(tier) of \(Self.tierCount); the next tier is \(xpToNextTier) XP away."
    }

    public var xpToNextTier: Int { isComplete ? 0 : Self.xpPerTier - xpIntoTier }

    public static func settledNote(_ rewards: [SettledReward]) -> String? {
        guard !rewards.isEmpty else { return nil }
        let n: Int = rewards.count
        return "Last season ended with \(n) earned \(n == 1 ? "reward" : "rewards") unclaimed. \(n == 1 ? "It is" : "They are") now in your account."
    }

    public static func tier(forXP xp: Int) -> Int { min(tierCount, max(0, xp) / xpPerTier) }
    public var xp: Int { min(Self.maxXP, max(0, earned) + max(0, carried) + min(Self.tierCount, max(0, boughtTiers)) * Self.xpPerTier) }
    public var reportedXP: Int { min(Self.maxXP, max(0, earned) + max(0, carried)) }
    public static let maxReportedXP = 100_000
    public var reportedTotalXP: Int { min(Self.maxReportedXP, max(0, earned) + max(0, carried)) }

    public var bonusXP: Int {
        let total: Int = max(0, earned) + max(0, carried) + min(Self.tierCount, max(0, boughtTiers)) * Self.xpPerTier
        return isComplete ? max(0, total - Self.maxXP) : 0
    }
    public var bonusReached: Int { bonusXP / SeasonBonusTrack.xpPerStep }
    public var bonusClaimedSteps: Int { max(0, bonusClaimed ?? 0) }
    public var bonusReady: Int { max(0, bonusReached - bonusClaimedSteps) }
    public var bonusIntoStep: Int { bonusXP % SeasonBonusTrack.xpPerStep }
    public var bonusProgress: Double { Double(bonusIntoStep) / Double(SeasonBonusTrack.xpPerStep) }
    public func bonusPrize(premium: Bool) -> SeasonBonusTrack.Prize {
        SeasonBonusTrack.prize(after: bonusClaimedSteps, through: bonusReached, premium: premium)
    }

    public mutating func claimBonus(premium: Bool, today: Int = SeasonCatalog.today()) -> SeasonBonusTrack.Prize? {
        guard isCurrent(today: today), bonusReady > 0 else { return nil }
        let prize: SeasonBonusTrack.Prize = bonusPrize(premium: premium)
        bonusClaimed = bonusReached
        return prize
    }

    public mutating func matchBonusClaimed(server count: Int, replace: Bool) {
        let n: Int = max(0, count)
        bonusClaimed = replace ? n : max(bonusClaimedSteps, n)
    }
    public var highestClaimed: Int { claimed.compactMap { (k: String) -> Int? in Int(k.dropFirst()) }.max() ?? 0 }
    public var tier: Int { max(Self.tier(forXP: xp), highestClaimed) }
    public var isComplete: Bool { tier >= Self.tierCount }
    public var xpIntoTier: Int { isComplete || tier > Self.tier(forXP: xp) ? 0 : xp % Self.xpPerTier }
    public var tierProgress: Double { isComplete ? 1 : Double(xpIntoTier) / Double(Self.xpPerTier) }

    public var progressText: String {
        if isComplete { return "Season complete: all \(Self.tierCount) tiers reached" }
        return "Tier \(tier) of \(Self.tierCount). \(xpIntoTier) of \(Self.xpPerTier) XP to tier \(tier + 1)"
    }

    @discardableResult
    public mutating func observe(_ profile: ProfileProgress, today: Int) -> Int {
        rollover(today: today)
        guard isCurrent(today: today) else { return 0 }
        let now: Int = min(Self.maxReportedXP, profile.seasonXP(seasonNumber))
        let gained: Int = max(0, now - earned)
        earned += gained
        return gained
    }

    @discardableResult
    public mutating func buyTiers(_ count: Int) -> Int {
        let room: Int = max(0, Self.tierCount - boughtTiers)
        let granted: Int = min(max(0, count), room)
        boughtTiers += granted
        return granted
    }

    public mutating func matchBoughtTiers(server count: Int, replace: Bool) {
        let n: Int = min(Self.tierCount, max(0, count))
        boughtTiers = replace ? n : max(boughtTiers, n)
    }

    public enum Track: String, Codable, Sendable { case free = "f", premium = "p" }

    public enum ClaimResult: Equatable, Sendable {
        case claimed(SeasonReward)
        case alreadyClaimed
        case tierNotReached
        case needsPlus
        case seasonEnded
        case noReward
    }

    static func key(_ track: Track, _ tier: Int) -> String { track.rawValue + String(tier) }
    public func isClaimed(_ track: Track, tier t: Int) -> Bool { claimed.contains(Self.key(track, t)) }

    public func canClaim(_ track: Track, tier t: Int, isPlus: Bool) -> Bool {
        guard reward(track, tier: t) != nil, t <= tier, !isClaimed(track, tier: t) else { return false }
        return track == .free || isPlus
    }

    public mutating func claim(_ track: Track, tier t: Int, isPlus: Bool, today: Int = SeasonCatalog.today()) -> ClaimResult {
        guard isCurrent(today: today) else { return .seasonEnded }
        guard let r = reward(track, tier: t, today: today) else { return .noReward }
        if isClaimed(track, tier: t) { return .alreadyClaimed }
        if t > tier { return .tierNotReached }
        if track == .premium && !isPlus { return .needsPlus }
        claimed.insert(Self.key(track, t)); owned.insert(r.id)
        if r.kind == .xp { owedXP += max(0, r.amount) }
        if equipped[r.kind.rawValue] == nil && r.kind.isEquippable && r.fitsPlayerCard { equipped[r.kind.rawValue] = r.id }
        return .claimed(r)
    }

    public mutating func claimAll(isPlus: Bool, today: Int = SeasonCatalog.today()) -> [SeasonReward] {
        var got: [SeasonReward] = []
        for t in 1...Self.tierCount {
            for track in [Track.free, .premium] {
                if case .claimed(let r) = claim(track, tier: t, isPlus: isPlus, today: today) { got.append(r) }
            }
        }
        return got
    }

    @discardableResult
    public mutating func revoke(_ track: Track, tier t: Int) -> Bool {
        guard claimed.remove(Self.key(track, t)) != nil else { return false }
        if let r = seasonDef?.rewards.first(where: { (x: SeasonReward) -> Bool in x.tier == t && x.premium == (track == .premium) }), r.kind == .xp {
            owedXP = max(0, owedXP - max(0, r.amount))
        }
        return true
    }

    public mutating func settle(xp paid: Int) { owedXP = max(0, owedXP - max(0, paid)) }

    public func claimableCount(isPlus: Bool) -> Int {
        (1...Self.tierCount).reduce(0) { n, t in n + [Track.free, .premium].filter { canClaim($0, tier: t, isPlus: isPlus) }.count }
    }

    public enum EquipOutcome: Equatable, Sendable {
        case equipped
        case notOwned
        case wornElsewhere(save: String)
    }

    public static let defaultSave = "current"

    public var currentSave: String { activeSave ?? Self.defaultSave }

    public mutating func activate(save: String) {
        guard activeSave != nil else { activeSave = save; return }
        let from: String = currentSave
        guard save != from else { return }
        var looks: [String: [String: String]] = otherLooks ?? [:]
        if !equipped.isEmpty { looks[from] = equipped }
        equipped = looks[save] ?? [:]
        looks[save] = nil
        otherLooks = looks.isEmpty ? nil : looks
        activeSave = save
    }

    public mutating func succeed(save old: String, with new: String) {
        guard old != new, old == currentSave else { return }
        activeSave = new
    }

    public mutating func retire(save: String) {
        if save == currentSave { equipped = [:]; return }
        otherLooks?[save] = nil
        if otherLooks?.isEmpty == true { otherLooks = nil }
    }

    public func wornElsewhere(_ itemID: String) -> String? {
        (otherLooks ?? [:]).sorted { $0.key < $1.key }.first { $0.value.values.contains(itemID) }?.key
    }

    private mutating func release(_ itemID: String, from save: String) {
        guard var look = otherLooks?[save] else { return }
        for (k, v) in look where v == itemID { look[k] = nil }
        otherLooks?[save] = look
    }

    @discardableResult
    public mutating func equip(_ id: String, replacing: Bool = false) -> EquipOutcome {
        guard owned.contains(id), let r = SeasonRewards.item(id), r.kind.isEquippable, r.fitsPlayerCard else { return .notOwned }
        if let other = wornElsewhere(id) {
            guard replacing else { return .wornElsewhere(save: other) }
            release(id, from: other)
        }
        equipped[r.kind.rawValue] = id
        return .equipped
    }

    public mutating func unequip(_ kind: SeasonReward.Kind) { equipped[kind.rawValue] = nil }

    public static let profileCardKey = "profileCard"

    @discardableResult
    public mutating func equipProfileCard(_ itemID: String?, replacing: Bool = false) -> EquipOutcome {
        guard let itemID else { equipped[Self.profileCardKey] = nil; return .equipped }
        guard CardCatalog.def(forItem: itemID)?.kind == .profile else { return .notOwned }
        if let other = wornElsewhere(itemID) {
            guard replacing else { return .wornElsewhere(save: other) }
            release(itemID, from: other)
        }
        equipped[Self.profileCardKey] = itemID
        return .equipped
    }

    public func profileCard(cabinet: Cabinet) -> CardDef? {
        guard let id = equipped[Self.profileCardKey], cabinet.contains(id), let d = CardCatalog.def(forItem: id), d.kind == .profile else { return nil }
        return d
    }

    public mutating func grantOwned(_ id: String) {
        guard let r = SeasonRewards.item(id) else { return }
        owned.insert(id)
        if equipped[r.kind.rawValue] == nil && r.kind.isEquippable && r.fitsPlayerCard { equipped[r.kind.rawValue] = id }
    }

    public mutating func own(_ id: String) {
        guard SeasonRewards.item(id) != nil else { return }
        owned.insert(id)
    }

    public mutating func keep(_ results: [BoxResult]) {
        for r in results {
            if case .cosmetic(let id) = r.content { own(id) }
        }
    }

    public var bonusSaveSlots: Int {
        SeasonRewards.all.filter { $0.kind == .saveSlot && owned.contains($0.id) }.count
            + GoldCosmetics.all.filter { $0.item.kind == .saveSlot && owned.contains($0.id) }.count
    }
}
