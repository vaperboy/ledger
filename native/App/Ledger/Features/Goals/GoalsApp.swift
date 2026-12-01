import SwiftUI
import GameCore
import Simulation
import Businesses

// The one place for every goal: battle pass on top, then Daily, Weekly, Season and Long-term.
struct GoalsApp: View {
    @Environment(GameStore.self) var store

    var body: some View {
        Group {
            if let e = store.engine { GoalsContent(engine: e) } else { Color.clear }
        }
        .appScreen(title: "Goals", subtitle: PhoneApp.season.subtitle)
        .accessibilityIdentifier("goals-app")
    }
}

enum GoalsTab: String, CaseIterable, Hashable {
    case daily = "Daily", weekly = "Weekly", season = "Season", long = "Long-term"
}

private struct GoalsFocusKey: EnvironmentKey { static let defaultValue: String? = nil }

extension EnvironmentValues {
    /// The goal or mission row a tap on Home asked to show.
    var goalsFocus: String? {
        get { self[GoalsFocusKey.self] }
        set { self[GoalsFocusKey.self] = newValue }
    }
}

/// Gives a row its scroll id and a short pulsing outline while it is the focused row.
private struct GoalFocusMark: ViewModifier {
    var id: String
    @Environment(\.goalsFocus) private var focus
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @State private var lit = false

    func body(content: Content) -> some View {
        content
            .id(id)
            .overlay(
                RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                    .strokeBorder(Theme.accent, lineWidth: 3).opacity(lit ? 1 : 0).allowsHitTesting(false)
            )
            .onAppear { pulse() }
            .onChange(of: focus) { _, _ in pulse() }
    }

    private func pulse() {
        guard focus == id else { lit = false; return }
        if reduceMotion { lit = true; return }
        lit = false
        withAnimation(.easeInOut(duration: 0.45).repeatCount(5, autoreverses: true)) { lit = true }
    }
}

struct GoalsContent: View {
    @Environment(GameStore.self) var store
    @ObservedObject private var season = SeasonModel.shared
    @State private var tab: GoalsTab = .daily
    @State private var focus: String?
    var engine: GameEngine

    var body: some View {
        let e = engine
        let claims: [GoalClaims.Claimable] = store.openGoalClaims
        let tick: Int = e.state.week * 7 + e.state.day
        VStack(spacing: 0) {
            GoalsPassStrip()
                .padding(.horizontal, Theme.Space.margin).padding(.top, Theme.Space.xs).padding(.bottom, Theme.Space.s)
            SectionTabs(items: GoalsTab.allCases, title: { (t: GoalsTab) -> String in t.rawValue }, selection: $tab,
                        badge: { (t: GoalsTab) -> Int in badge(t, claims) })
            // The pass strip and the tabs stay put; each tab is a page that slides with the finger.
            SegmentPager(items: GoalsTab.allCases, selection: $tab) { (t: GoalsTab) in
                ScrollViewReader { (proxy: ScrollViewProxy) in
                    ScrollView {
                        VStack(alignment: .leading, spacing: Theme.Space.l) {
                            switch t {
                            case .daily: GoalsDailyTab(engine: e)
                            case .weekly: GoalsWeeklyTab()
                            case .season: GoalsSeasonTab()
                            case .long: GoalsLongTab(engine: e, claims: claims, claim: claim)
                            }
                        }
                        .environment(\.goalsFocus, focus)
                        .padding(.horizontal, Theme.Space.margin).padding(.top, Theme.Space.m).padding(.bottom, 40)
                        .frame(maxWidth: 760, alignment: .leading).frame(maxWidth: .infinity)
                    }
                    .scrollIndicators(.hidden)
                    .scrollBounceBehavior(.basedOnSize)
                    .onChange(of: focus) { _, _ in scrollToFocus(proxy) }
                    .onAppear { scrollToFocus(proxy) }
                }
            }
        }
        .ledgerBackground()
        .onAppear { season.refreshSeason(); store.syncMissions(); takeTab() }
        .onChange(of: store.appRequest) { _, _ in takeTab() }
        .onChange(of: tick) { _, _ in store.syncMissions() }
    }

    private func takeTab() {
        guard let r = store.takeGoalsRequest() else { return }
        tab = r.tab
        focus = r.focus
        guard let f = r.focus else { return }
        // The highlight lasts a few seconds, then the row returns to normal.
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_800_000_000)
            if focus == f { focus = nil }
        }
    }

    /// Scrolls the focused row to the middle once its tab page is on screen; unknown ids do nothing.
    private func scrollToFocus(_ proxy: ScrollViewProxy) {
        guard let f = focus else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            withAnimation(.smooth(duration: 0.4)) { proxy.scrollTo(f, anchor: .center) }
        }
    }

    private func ready(_ p: PlayMissions.Period) -> Int { store.missionsReady.filter { (m: PlayMissions.Entry) -> Bool in m.period == p }.count }

    private func badge(_ t: GoalsTab, _ claims: [GoalClaims.Claimable]) -> Int {
        switch t {
        case .daily: return ready(.day)
        case .weekly: return ready(.week)
        case .season: return ready(.season)
        case .long: return claims.count
        }
    }

    private func claim(_ c: GoalClaims.Claimable) {
        store.claimGoal(c.kind, id: c.goalID)
    }
}

// MARK: Battle pass summary

struct GoalsPassStrip: View {
    @Environment(GameStore.self) var store
    @Environment(Entitlements.self) private var ent
    @ObservedObject private var season = SeasonModel.shared

    private func next(_ pass: SeasonPass, _ track: SeasonPass.Track) -> SeasonReward? {
        guard pass.tier < SeasonPass.tierCount else { return nil }
        return ((pass.tier + 1)...SeasonPass.tierCount).lazy.compactMap { (t: Int) -> SeasonReward? in pass.reward(track, tier: t) }.first
    }

    var body: some View {
        let pass: SeasonPass = season.pass
        let premium: Bool = season.premiumOpen(plus: ent.isPlus, founder: ent.isFounder)
        let open: Int = pass.claimableCount(isPlus: premium)
        let left: Int = pass.daysLeft(today: season.today)
        let free: SeasonReward? = next(pass, .free)
        let paid: SeasonReward? = premium ? next(pass, .premium) : nil
        let upcoming: SeasonReward? = [free, paid].compactMap { (r: SeasonReward?) -> SeasonReward? in r }.min { (a: SeasonReward, b: SeasonReward) -> Bool in a.tier < b.tier }
        NavigationLink {
            SeasonView().appScreen(title: "Season Pass", subtitle: "Tiers and rewards")
        } label: {
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                HStack(alignment: .firstTextBaseline, spacing: Theme.Space.s) {
                    Text("Battle pass").textStyle(.label, tint: Theme.gold)
                    Text("Season \(pass.seasonNumber)").textStyle(.caption)
                    Spacer(minLength: Theme.Space.s)
                    if open > 0 { MBStatusPill(text: open == 1 ? "1 reward ready" : "\(open) rewards ready", state: .ok) }
                    else { Text(left == 1 ? "Ends tomorrow" : "\(left) days left").textStyle(.caption) }
                }
                HStack(alignment: .firstTextBaseline) {
                    Text(pass.isComplete ? "All \(SeasonPass.tierCount) levels reached" : "Level \(pass.tier) of \(SeasonPass.tierCount)").textStyle(.headline, numeric: true)
                    Spacer(minLength: Theme.Space.s)
                    if !pass.isComplete { Text("\(pass.xpIntoTier) / \(SeasonPass.xpPerTier) XP").textStyle(.caption, numeric: true) }
                    LedgerGlyph(glyph: Glyph.chevron, size: Theme.Icon.small, tint: Theme.inkFaint)
                }
                ProgressLine(fraction: pass.tierProgress, tint: Theme.gold, height: 5)
                if let upcoming {
                    HStack(spacing: Theme.Space.s) {
                        RewardThumb(item: Unlockable(upcoming), size: 30, opensPreview: false)
                        Text("Next reward, level \(upcoming.tier): \(upcoming.title)").textStyle(.caption, tint: Theme.ink).lineLimit(1)
                    }
                }
            }
            .padding(Theme.Space.m)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).fill(MB.well))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens the full battle pass")
        .accessibilityIdentifier("goals-pass")
    }
}

// MARK: Shared pieces

struct GoalsCard<Content: View>: View {
    var highlight: Bool = false
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .padding(Theme.Space.m)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous).fill(Theme.surface))
            .overlay(RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous).strokeBorder(highlight ? Theme.accent : Theme.line, lineWidth: highlight ? 1.5 : 1))
    }
}

struct GoalsGroup<Content: View>: View {
    var title: String
    var note: String = ""
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            Text(title).textStyle(.label, tint: Theme.inkFaint)
            if !note.isEmpty { Text(note).textStyle(.caption).fixedSize(horizontal: false, vertical: true) }
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct GoalRowView: View {
    @Environment(GameStore.self) var store
    var line: GoalLine
    var claim: (GoalClaims.Claimable) -> Void

    var body: some View {
        let opens: Bool = !line.link.isEmpty
        GoalsCard(highlight: line.current) {
            HStack(alignment: .center, spacing: Theme.Space.m) {
                Button {
                    guard opens else { return }
                    MBHaptics.play(.tick)
                    _ = store.openLadderLink(line.link)
                } label: {
                    HStack(alignment: .center, spacing: Theme.Space.m) {
                        mark
                        VStack(alignment: .leading, spacing: Theme.Space.xxs) {
                            Text(line.title.tidyMoney).textStyle(.headline, tint: line.done && line.claim == nil ? Theme.inkSoft : nil).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                            if !line.detail.isEmpty {
                                Text(line.detail.tidyMoney).textStyle(.caption).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                            }
                            if let words = rewardWords {
                                HStack(alignment: .center, spacing: Theme.Space.xs) {
                                    ForEach(Array(rewardItems.enumerated()), id: \.offset) { (_: Int, it: Unlockable) in
                                        RewardThumb(item: it, size: 28, opensPreview: false, dimmed: line.done && line.claim == nil)
                                    }
                                    Text(words).textStyle(.caption, tint: Theme.accent).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        if opens && line.claim == nil { LedgerGlyph(glyph: Glyph.chevron, size: Theme.Icon.small, tint: Theme.inkFaint) }
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressableStyle())
                .disabled(!opens)
                .accessibilityElement(children: .combine)
                .accessibilityHint(opens ? "Goes to where it is done" : "")
                if let c = line.claim {
                    Button { claim(c) } label: {
                        Text("Claim").textStyle(.body, tint: Theme.accentInk, weight: .semibold)
                            .padding(.horizontal, Theme.Space.l).frame(minHeight: 44)
                            .background(Capsule().fill(Theme.accent))
                    }
                    .buttonStyle(PressableStyle())
                    .accessibilityLabel("Claim " + line.title)
                    .accessibilityIdentifier("claim-" + c.id)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .modifier(GoalFocusMark(id: line.id))
    }

    @ViewBuilder private var mark: some View {
        if let p = line.progress {
            GoalRing(progress: p, done: line.done)
        } else if line.done {
            GoalRing(progress: 1, done: true)
        } else {
            Circle().strokeBorder(line.current ? Theme.gold : Theme.border, lineWidth: 3).frame(width: 38, height: 38).accessibilityHidden(true)
        }
    }

    /// The pictures of what the goal pays: the outfit or other reward it names, and its cash.
    private var rewardItems: [Unlockable] {
        var out: [Unlockable] = []
        if !line.reward.isEmpty { out.append(Unlockable.goalReward(line.reward)) }
        if let c = line.claim, c.cash > 0 { out.append(.cash("+" + store.short(c.cash))) }
        return out
    }

    private var rewardWords: String? {
        var parts: [String] = []
        if !line.reward.isEmpty { parts.append(line.reward) }
        if let c = line.claim, c.cash > 0 { parts.append("+" + store.short(c.cash)) }
        if parts.isEmpty { return nil }
        return (line.done && line.claim == nil ? "" : "Reward: ") + parts.joined(separator: ". ")
    }
}

// One mission: ring, what to do, what it pays, and a Claim button once it is finished.
struct MissionRowView: View {
    @Environment(GameStore.self) var store
    var entry: PlayMissions.Entry

    private var meta: String {
        if entry.claimed { return "Reward claimed" }
        if entry.done { return "Finished" }
        return GoalsFeed.progressWords(entry.fraction)
    }

    /// What the mission pays, each with its picture: XP, cash and gold.
    private var rewards: some View {
        HStack(spacing: Theme.Space.m) {
            RewardChip(item: .xp(entry.xp), text: "+\(entry.xp) XP", size: 26)
            RewardChip(item: .cash("+" + store.short(entry.cash)), text: "+" + store.short(entry.cash), size: 26)
            if entry.gold > 0 { RewardChip(item: .gold(entry.gold), text: "+\(entry.gold)", size: 26) }
        }
    }

    var body: some View {
        GoalsCard(highlight: entry.ready) {
            HStack(alignment: .center, spacing: Theme.Space.m) {
                GoalRing(progress: entry.fraction, done: entry.done)
                VStack(alignment: .leading, spacing: Theme.Space.xxs) {
                    Text(entry.title.tidyMoney).textStyle(.headline, tint: entry.claimed ? Theme.inkSoft : nil)
                        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                    Text(meta).textStyle(.caption).fixedSize(horizontal: false, vertical: true)
                    if !entry.claimed { rewards }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if entry.ready {
                    Button { store.claimMission(entry) } label: {
                        Text("Claim").textStyle(.body, tint: Theme.accentInk, weight: .semibold)
                            .padding(.horizontal, Theme.Space.l).frame(minHeight: 44)
                            .background(Capsule().fill(Theme.accent))
                    }
                    .buttonStyle(PressableStyle())
                    .accessibilityLabel("Claim " + entry.title)
                    .accessibilityIdentifier("claim-mission-" + entry.id)
                }
            }
            .frame(minHeight: 44)
            .accessibilityElement(children: .contain)
        }
        .modifier(GoalFocusMark(id: entry.id))
    }
}

struct MissionList: View {
    @Environment(GameStore.self) var store
    var period: PlayMissions.Period
    var title: String
    var note: String

    var body: some View {
        let rows: [PlayMissions.Entry] = store.missionEntries(period)
        GoalsGroup(title: title, note: note) {
            if rows.isEmpty {
                GoalsCard { Text("New missions appear once your first company is open.").textStyle(.body, tint: Theme.inkSoft).frame(minHeight: 44, alignment: .leading) }
            }
            ForEach(rows) { (r: PlayMissions.Entry) in MissionRowView(entry: r) }
        }
    }
}

// MARK: Daily

struct GoalsDailyTab: View {
    @ObservedObject private var login = StreakModel.shared
    var engine: GameEngine

    var body: some View {
        MissionList(period: .day, title: "Today's missions", note: "Four easy ones and one hard one. A fresh set comes every day.")
        GoalsGroup(title: "Streaks") { streaks }
    }

    private var streaks: some View {
        let info: PlayerGoals.StreakInfo = PlayerGoals.streakInfo(engine.state)
        let play: Int = PlayStreak.current(engine.state, today: GameStore.calendarDay())
        var goalNote: String = "Best " + days(info.best)
        if let m = info.nextMilestone { goalNote += ". Next reward at " + days(m) }
        if info.protectionTokens > 0 { goalNote += ". A missed day is covered once" }
        return GoalsCard {
            VStack(spacing: 0) {
                LedgerRow(leading: .symbol("flame.fill"), leadingTint: info.count > 0 ? Theme.warn : Theme.inkFaint, title: "Mission streak",
                          subtitle: "Finish two daily missions a day. " + goalNote, value: days(info.count), density: .compact)
                Hairline()
                LedgerRow(leading: .symbol("calendar"), leadingTint: login.streak.count > 0 ? Theme.warn : Theme.inkFaint, title: "Login streak",
                          subtitle: login.line.isEmpty ? "Open the game each day for a season box." : login.line, value: days(login.streak.count), density: .compact)
                Hairline()
                LedgerRow(leading: .symbol("play.fill"), leadingTint: play > 0 ? Theme.warn : Theme.inkFaint, title: "Play streak",
                          subtitle: "Days in a row you played.", value: days(play), density: .compact)
            }
        }
    }

    private func days(_ n: Int) -> String { n == 1 ? "1 day" : "\(n) days" }
}

// MARK: Weekly

struct GoalsWeeklyTab: View {
    var body: some View {
        MissionList(period: .week, title: "This week's missions", note: "Bigger goals that take a few sittings. New ones every week.")
    }
}

// MARK: Season

struct GoalsSeasonTab: View {
    @Environment(Entitlements.self) private var ent
    @ObservedObject private var season = SeasonModel.shared

    var body: some View {
        let pass: SeasonPass = season.pass
        let premium: Bool = season.premiumOpen(plus: ent.isPlus, founder: ent.isFounder)
        let left: Int = pass.daysLeft(today: season.today)
        GoalsGroup(title: "This season") {
            GoalsCard {
                VStack(alignment: .leading, spacing: Theme.Space.xs) {
                    Text(pass.progressText).textStyle(.headline).fixedSize(horizontal: false, vertical: true)
                    Text(left == 1 ? "Season \(pass.seasonNumber) ends tomorrow" : "Season \(pass.seasonNumber) ends in \(left) days").textStyle(.caption)
                    if let ending = pass.endingNote(today: season.today, isPlus: premium) {
                        Text(ending).textStyle(.caption, tint: Theme.warn).fixedSize(horizontal: false, vertical: true)
                    } else if let missed = pass.missedNote, left > SeasonPass.seasonDays - 7 {
                        Text(missed).textStyle(.caption).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        MissionList(period: .season, title: "This month's missions", note: "The long ones. New ones every 30 days. Finished missions of any kind also fill the pass.")
    }
}

// MARK: Long-term

struct GoalsLongTab: View {
    @Environment(GameStore.self) var store
    @State private var showLadder = false
    var engine: GameEngine
    var claims: [GoalClaims.Claimable]
    var claim: (GoalClaims.Claimable) -> Void

    var body: some View {
        let e = engine
        let missions: [GoalLine] = GoalsFeed.missions(e, claims: claims)
        let career = GoalsFeed.career(e, claims: claims)
        level(e)
        if !missions.isEmpty {
            GoalsGroup(title: "Missions", note: "The first steps of running a company.") {
                ForEach(missions) { (l: GoalLine) in GoalRowView(line: l, claim: claim) }
            }
        }
        GoalsGroup(title: "Career") {
            rank(e)
            ForEach(career.open) { (l: GoalLine) in GoalRowView(line: l, claim: claim) }
            if career.finished > 0 {
                Text(career.finished == 1 ? "1 career goal finished." : "\(career.finished) career goals finished.").textStyle(.caption)
            }
        }
    }

    private func level(_ e: GameEngine) -> some View {
        let info: PlayerLevel.Info = e.playerLevel
        return GoalsGroup(title: "Your level") {
            Button { MBHaptics.play(.tick); showLadder = true } label: {
                GoalsCard {
                    VStack(alignment: .leading, spacing: Theme.Space.s) {
                        HStack(spacing: Theme.Space.s) {
                            Text("Level \(info.level)").textStyle(.headline, numeric: true)
                            Spacer(minLength: Theme.Space.s)
                            Text(info.xpForNext == 0 ? "Max level" : "\(info.xpIntoLevel) / \(info.xpForNext) XP").textStyle(.caption, numeric: true)
                            LedgerGlyph(glyph: Glyph.chevron, size: Theme.Icon.small, tint: Theme.inkFaint)
                        }
                        ProgressLine(fraction: info.progress, tint: Theme.gold, height: 5)
                        HomeNextUnlock(engine: e)
                    }
                    .frame(minHeight: 44)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(PressableStyle())
            .accessibilityHint("Shows every level and what it unlocks")
            .accessibilityIdentifier("goals-level")
        }
        .levelLadderPopup(isPresented: $showLadder, engine: e)
    }

    private func rank(_ e: GameEngine) -> some View {
        let st: Career.RankStatus = e.careerStatus
        let line: String = st.next.map { "Next: \($0.title). \(st.missing)" } ?? "You are at the top of the ladder."
        return GoalsCard {
            HStack(spacing: Theme.Space.m) {
                GoalRing(progress: st.progress, done: st.next == nil, size: 52, label: "\(Int(saturating: (st.progress * 100).rounded()))%")
                VStack(alignment: .leading, spacing: Theme.Space.xxs) {
                    Text(st.rank.title).textStyle(.headline)
                    Text(line).textStyle(.caption).fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(minHeight: 44)
            .accessibilityElement(children: .combine)
        }
    }
}
