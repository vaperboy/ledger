import SwiftUI
import GameCore
import Simulation
import Businesses
import Countries

struct MissionCardSummary: Equatable, Identifiable {
    var id: String
    var title: String
    var fraction: Double
    var done: Bool
    var ready: Bool
    var claimed: Bool
    var xp: Int
    var cashText: String
    var gold: Int
    var entry: PlayMissions.Entry
}

struct GoalLineSummary: Equatable, Identifiable {
    var id: String
    var title: String
    var detail: String
    var progress: Double?
    var done: Bool
    var current: Bool
    var link: String
    var claim: GoalClaims.Claimable?
    var reward: String
    var cashText: String
}

struct RankSummary: Equatable {
    var title: String
    var progress: Double
    var percentText: String
    var nextLine: String
    var atTop: Bool
}

struct StreakSummary: Equatable {
    var mission: Int
    var login: Int
    var play: Int
    var atRisk: Bool
    var missionNote: String
    var loginNote: String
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
    var note: String?
}

struct GoalsSummary: ScreenSummary {
    var badges: [GoalsTab: Int]
    var daily: [MissionCardSummary]
    var weekly: [MissionCardSummary]
    var season: [MissionCardSummary]
    var ladder: [GoalLineSummary]
    var career: [GoalLineSummary]
    var careerDone: [String]
    var rank: RankSummary
    var level: PlayerLevel.Info
    var streaks: StreakSummary
    var weekDays: [Double?]
    var pass: PassStripSummary
    var nextUnlock: LockedFeatureSummary?

    @MainActor
    static func make(_ e: GameEngine, pass sp: SeasonPass, today: Int, premium: Bool, login: StreakModel) -> GoalsSummary {
        let cur: Currency = e.homeCurrency
        func cards(_ p: PlayMissions.Period) -> [MissionCardSummary] {
            e.missionEntries(p).map { (m: PlayMissions.Entry) -> MissionCardSummary in
                MissionCardSummary(id: m.id, title: m.title.tidyMoney, fraction: m.fraction, done: m.done, ready: m.ready, claimed: m.claimed,
                                   xp: m.xp, cashText: ("+" + cur.short(m.cash)).tidyMoney, gold: m.gold, entry: m)
            }
        }
        let daily: [MissionCardSummary] = cards(.day)
        let claims: [GoalClaims.Claimable] = e.claimableGoals(now: Date()).filter { (c: GoalClaims.Claimable) -> Bool in c.kind != .daily }
        func goal(_ l: GoalLine) -> GoalLineSummary {
            let cash: Double = l.claim?.cash ?? 0
            return GoalLineSummary(id: l.id, title: l.title.tidyMoney, detail: l.detail.tidyMoney, progress: l.progress, done: l.done, current: l.current,
                                   link: l.link, claim: l.claim, reward: l.reward, cashText: cash > 0 ? ("+" + cur.short(cash)).tidyMoney : "")
        }
        let career = GoalsFeed.career(e, claims: claims)
        func ready(_ p: PlayMissions.Period) -> Int { e.missionsReady.filter { (m: PlayMissions.Entry) -> Bool in m.period == p }.count }
        let badges: [GoalsTab: Int] = [.daily: ready(.day), .weekly: ready(.week), .season: ready(.season), .long: claims.count]
        let st: Career.RankStatus = e.careerStatus
        let rank = RankSummary(title: st.rank.title, progress: st.progress, percentText: "\(Int(saturating: (st.progress * 100).rounded()))%",
                               nextLine: st.next.map { "Next: \($0.title). \(st.missing)" } ?? "You are at the top of the ladder.", atTop: st.next == nil)
        let info: PlayerGoals.StreakInfo = PlayerGoals.streakInfo(e.state)
        func days(_ n: Int) -> String { n == 1 ? "1 day" : "\(n) days" }
        var note: String = "Finish two daily missions a day. Best " + days(info.best)
        if let m = info.nextMilestone { note += ". Next reward at " + days(m) }
        if info.protectionTokens > 0 { note += ". A missed day is covered once" }
        let doneToday: Int = daily.filter { (m: MissionCardSummary) -> Bool in m.done }.count
        let streaks = StreakSummary(mission: info.count, login: login.streak.count, play: PlayStreak.current(e.state, today: GameStore.calendarDay()),
                                    atRisk: info.count > 0 && doneToday < 2, missionNote: note,
                                    loginNote: login.line.isEmpty ? "Open the game each day for a season box." : login.line)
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
        var seasonNote: String? = sp.endingNote(today: today, isPlus: premium)
        if seasonNote == nil, let missed = sp.missedNote, left > SeasonPass.seasonDays - 7 { seasonNote = missed }
        let pass = PassStripSummary(seasonNumber: sp.seasonNumber, tier: sp.tier, complete: sp.isComplete, xpIntoTier: sp.xpIntoTier,
                                    tierProgress: sp.tierProgress, open: sp.claimableCount(isPlus: premium), daysLeft: left, nextTier: next?.tier ?? 0,
                                    nextTitle: next?.title ?? "", nextItemID: next?.id ?? "", note: seasonNote)
        return GoalsSummary(badges: badges, daily: daily, weekly: cards(.week), season: cards(.season),
                            ladder: GoalsFeed.missions(e, claims: claims).map(goal), career: career.open.map(goal), careerDone: career.finished,
                            rank: rank, level: e.playerLevel, streaks: streaks, weekDays: weekDays, pass: pass,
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
