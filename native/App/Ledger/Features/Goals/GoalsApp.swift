import SwiftUI
import GameCore
import Simulation

struct GoalsApp: View {
    @Environment(GameStore.self) var store

    var body: some View {
        Group {
            if store.engine != nil { GoalsContent() } else { Color.clear }
        }
        .coachAnchor(.goalsPage)
        .accessibilityIdentifier("goals-app")
        .mbScreen(title: "Goals", accent: PhoneApp.goals.mbAccent) { MBGoldPill(id: "goals") }
    }
}

enum GoalsTab: String, CaseIterable, Hashable {
    case daily = "Day", weekly = "Week", season = "Season", ladder = "Ladder"
}

struct FoldedClaim: Equatable {
    var claim: RewardClaim
    var line: GoalLineSummary?
}

struct GoalsContent: View {
    @Environment(GameStore.self) var store
    @Environment(Entitlements.self) private var ent
    @Environment(\.dynamicTypeSize) private var type
    @ObservedObject private var season = SeasonModel.shared
    @ObservedObject private var login = StreakModel.shared
    @State private var summary: GoalsSummary?
    @DayKept("goals") private var tab: GoalsTab = .daily
    @State private var focus: String?
    @State private var flash: String?
    @State private var folded: [String: FoldedClaim] = [:]

    var body: some View {
        VStack(spacing: 0) {
            if let s = summary {
                tabs(s)
                if tab != .season, !type.isAccessibilitySize {
                    passStrip(s).padding(.horizontal, MB.Space.page).padding(.top, MB.Space.s)
                }
                MBPager(items: GoalsTab.allCases, selection: $tab) { (t: GoalsTab) in
                    ScrollViewReader { (proxy: ScrollViewProxy) in
                        ScrollView {
                            page(t, s)
                                .padding(.horizontal, MB.Space.page).padding(.top, MB.Space.m).padding(.bottom, MB.Space.xxl + MB.Space.xl)
                                .frame(maxWidth: 760, alignment: .leading).frame(maxWidth: .infinity)
                        }
                        .scrollIndicators(.hidden)
                        .scrollBounceBehavior(.basedOnSize)
                        .onPreferenceChange(GoalFrames.self) { (f: [String: CGRect]) in GoalFrameBox.frames = f }
                        .onChange(of: focus) { _, _ in scrollToFocus(proxy) }
                        .onAppear { scrollToFocus(proxy) }
                    }
                }
            } else {
                Spacer()
            }
        }
        .task(id: store.revision &+ season.pass.xp &+ season.pass.owedXP) {
            store.payOwedXP()
            rebuild()
        }
        .onAppear { season.refreshSeason(); store.syncMissions(); takeTab() }
        .onChange(of: store.appRequest) { _, _ in takeTab() }
    }

    private func rebuild() {
        guard let e = store.engine else { return }
        let premium: Bool = season.premiumClaimable(plus: ent.isPlus, founder: ent.isFounder)
        summary = GoalsSummary.make(e, pass: season.pass, today: season.today, premium: premium, login: login)
    }

    private func tabs(_ s: GoalsSummary) -> some View {
        MBSegmented(selection: $tab, items: GoalsTab.allCases, title: { (t: GoalsTab) -> String in t.rawValue },
                    style: .tabs, label: "Goals", identifier: { (t: GoalsTab) -> String in "goals-tab-" + t.rawValue }, badges: s.badges)
            .padding(.horizontal, MB.Space.page)
    }

    private func passStrip(_ s: GoalsSummary) -> some View {
        GoalsPassStrip(pass: s.pass, open: { tab = .season })
    }

    @ViewBuilder private func page(_ t: GoalsTab, _ s: GoalsSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            if t != .season, type.isAccessibilitySize { passStrip(s) }
            switch t {
            case .daily:
                GoalsOverviewCard(summary: s)
                MissionSection(title: "Today's goals", rows: s.daily, period: "today", flash: flash, folded: folded, settle: settle)
                StreakCard(streak: s.streak)
            case .weekly:
                WeekPlanner(days: s.weekDays, current: store.engine?.state.day ?? 0)
                MissionSection(title: "This week's goals", rows: s.weekly, period: "this week", flash: flash, folded: folded, settle: settle)
            case .season:
                SeasonTrackSection()
            case .ladder:
                LadderPage(summary: s, flash: flash, folded: folded, settle: settle)
            }
        }
    }

    private func settle(_ key: String, _ folding: FoldedClaim, _ frames: [String: CGRect]) {
        withAnimation(MBMotion.enter) { folded[key] = folding }
        ClaimCascade.play([folding.claim], from: frames, pill: "goals")
        let hold: Double = folding.claim.item == nil ? 1.3 : 4
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(hold))
            withAnimation(MBMotion.exit) { folded[key] = nil }
        }
    }

    private func takeTab() {
        guard let r = store.takeGoalsRequest() else { return }
        tab = r.tab
        focus = r.focus
        guard let f = r.focus else { return }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(0.4))
            flash = f
            try? await Task.sleep(for: .seconds(1.2))
            if flash == f { flash = nil }
            if focus == f { focus = nil }
        }
    }

    private func scrollToFocus(_ proxy: ScrollViewProxy) {
        guard let f = focus else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            withAnimation(MBMotion.enter) { proxy.scrollTo(f, anchor: .center) }
        }
    }
}
