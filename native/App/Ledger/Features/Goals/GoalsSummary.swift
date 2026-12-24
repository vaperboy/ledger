import SwiftUI
import GameCore
import Simulation
import Businesses

struct MissionCardSummary: Equatable, Identifiable {
    var id: String
    var title: String
    var fraction: Double
    var done: Bool
    var ready: Bool
    var claimed: Bool
    var progress: Double
    var target: Double
    var xp: Int
    var gold: Int
    var entry: PlayMissions.Entry

    static func words(progress: Double, target: Double, money: Bool, amount: (Double) -> String) -> String {
        let shown: Double = progress.rounded(.down)
        let goal: Double = target.rounded(.up)
        if !money { return "\(Int(shown).formatted()) of \(Int(goal).formatted())" }
        return goal <= 1 ? "Not done yet" : amount(shown) + " of " + amount(goal)
    }
}

struct GoalLineSummary: Equatable, Identifiable {
    var id: String
    var title: String
    var detail: String
    var done: Bool
    var current: Bool
    var link: String
    var claim: GoalClaims.Claimable?
    var reward: String
}

struct RankSummary: Equatable {
    var title: String
    var nextLine: String
}

struct StreakSummary: Equatable {
    var days: Int
    var note: String
}

struct PassStripSummary: Equatable {
    var seasonNumber: Int
    var tier: Int
    var complete: Bool
    var xpIntoTier: Int
    var tierProgress: Double
    var open: Int
    var daysLeft: Int
    var nextTier: Int
    var nextTitle: String
    var nextItemID: String
}

struct GoalsCount: Equatable {
    var done: Int
    var total: Int

    var text: String { "\(done) of \(total)" }
}

struct GoalsSummary: ScreenSummary {
    var badges: [GoalsTab: Int]
    var daily: [MissionCardSummary]
    var weekly: [MissionCardSummary]
    var ladder: [GoalLineSummary]
    var rank: RankSummary
    var level: PlayerLevel.Info
    var streak: StreakSummary
    var weekDays: [Double?]
    var pass: PassStripSummary
    var nextUnlock: LockedFeatureSummary?

    var today: GoalsCount { Self.claimed(daily) }
    var thisWeek: GoalsCount { Self.claimed(weekly) }
    var firstSteps: GoalsCount { Self.finished(ladder) }

    var xpLine: String {
        level.xpForNext == 0 ? "You reached the highest level." : "\(level.xpIntoLevel.formatted()) of \(level.xpForNext.formatted()) XP to level \(level.level + 1)"
    }

    static func claimed(_ rows: [MissionCardSummary]) -> GoalsCount {
        GoalsCount(done: rows.filter { (m: MissionCardSummary) -> Bool in m.claimed }.count, total: rows.count)
    }

    static func finished(_ lines: [GoalLineSummary]) -> GoalsCount {
        GoalsCount(done: lines.filter { (l: GoalLineSummary) -> Bool in l.done && l.claim == nil }.count, total: lines.count)
    }

    @MainActor
    static func make(_ e: GameEngine, pass sp: SeasonPass, today: Int, premium: Bool, login: StreakModel) -> GoalsSummary {
        func cards(_ p: PlayMissions.Period) -> [MissionCardSummary] {
            e.missionEntries(p).map { (m: PlayMissions.Entry) -> MissionCardSummary in
                MissionCardSummary(id: m.id, title: m.title, fraction: m.fraction, done: m.done, ready: m.ready, claimed: m.claimed,
                                   progress: m.progress, target: m.target, xp: m.xp, gold: m.gold, entry: m)
            }
        }
        let claims: [GoalClaims.Claimable] = e.claimableGoals
        func line(_ l: GoalLine) -> GoalLineSummary {
            GoalLineSummary(id: l.id, title: l.title, detail: l.detail, done: l.done, current: l.current, link: l.link, claim: l.claim, reward: l.reward)
        }
        func ready(_ p: PlayMissions.Period) -> Int { e.missionsReady.filter { (m: PlayMissions.Entry) -> Bool in m.period == p }.count }
        let level: PlayerLevel.Info = e.playerLevel
        let open: Int = sp.claimableCount(isPlus: premium)
        let badges: [GoalsTab: Int] = [.daily: ready(.day), .weekly: ready(.week), .season: open, .ladder: claims.count]
        let rank = RankSummary(title: e.playerRank.title,
                               nextLine: PlayerRanks.next(afterLevel: level.level).map { (r: PlayerRanks.Rank) -> String in "Next rank: \(r.title) at level \(r.level)" } ?? "You hold the top rank.")
        func days(_ n: Int) -> String { n == 1 ? "1 day" : "\(n) days" }
        let streak = StreakSummary(days: login.streak.count,
                                   note: login.line.isEmpty ? "Open the game each day for gold and a Season box every \(LoginStreakRules.boxEvery) days." : login.line + " Best " + days(login.streak.best) + ".")
        let weekDays: [Double?] = (0..<7).map { (i: Int) -> Double? in i < e.state.day ? 1 : nil }
        let left: Int = sp.daysLeft(today: today)
        var next: SeasonReward?
        if sp.tier < SeasonPass.tierCount {
            for t in (sp.tier + 1)...SeasonPass.tierCount {
                let free: SeasonReward? = sp.reward(.free, tier: t)
                let paid: SeasonReward? = premium ? sp.reward(.premium, tier: t) : nil
                if let r = free ?? paid { next = r; break }
            }
        }
        let pass = PassStripSummary(seasonNumber: sp.seasonNumber, tier: sp.tier, complete: sp.isComplete, xpIntoTier: sp.xpIntoTier,
                                    tierProgress: sp.tierProgress, open: open, daysLeft: left, nextTier: next?.tier ?? 0,
                                    nextTitle: next?.title ?? "", nextItemID: next?.id ?? "")
        return GoalsSummary(badges: badges, daily: cards(.day), weekly: cards(.week), ladder: GoalsFeed.ladder(e, claims: claims).map(line),
                            rank: rank, level: level, streak: streak, weekDays: weekDays, pass: pass,
                            nextUnlock: LevelGates.nextLocked(e.state).map { (f: LevelFeature) -> LockedFeatureSummary in LockedFeatureSummary.make(f, e.state) })
    }
}

enum ClaimCascade {
    static let animated = 8
    static let step = 0.08

    @MainActor
    static func play(_ claims: [RewardClaim], from frames: [String: CGRect], pill: String) {
        guard !claims.isEmpty else { return }
        MBHaptics.play(.rewardRise)
        MBSound.play(.reward)
        for (i, c) in claims.enumerated() {
            guard let from = frames[c.id] else { continue }
            let delay: Double = i < animated ? Double(i) * step : 0
            if c.gold > 0 { MBRewardFlight.shared.lift(.gold(c.gold), from: from, delay: delay) }
            if let item = c.item { MBRewardFlight.shared.send(item, from: from, to: .storeTab, delay: delay) }
        }
    }
}
