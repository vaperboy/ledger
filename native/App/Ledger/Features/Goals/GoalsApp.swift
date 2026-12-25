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
    case missions = "Missions", pass = "Battle Pass"

    var identifier: String { self == .missions ? "goals-tab-Missions" : "goals-tab-Pass" }
}

struct FoldedClaim: Equatable {
    var claim: RewardClaim
    var line: GoalLineSummary?
}

struct GoalsContent: View {
    @Environment(GameStore.self) var store
    @Environment(\.mbTabActive) private var tabActive
    @Environment(Entitlements.self) private var ent
    @ObservedObject private var season = SeasonModel.shared
    @ObservedObject private var login = StreakModel.shared
    @State private var summary: GoalsSummary?
    @DayKept("goals") private var tab: GoalsTab = .missions
    @State private var focus: String?
    @State private var flash: String?
    @State private var folded: [String: FoldedClaim] = [:]
    @State private var moment: ClaimMomentContent?
    @State private var showUpgrade = false
    @Environment(\.mbPalette) private var palette
    @Environment(\.mbAccent) private var accent

    var body: some View {
        VStack(spacing: 0) {
            if let s = summary {
                tabs(s)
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
        .overlay {
            if let m = moment {
                ClaimMoment(content: m, tint: palette.ink(MB.brass, accent), done: { withAnimation(MBMotion.exit) { moment = nil } })
                    .id(m.id)
                    .transition(.opacity)
            }
        }
        .navigationDestination(isPresented: $showUpgrade) { PremiumPassPage() }
        .task(id: tabActive ? store.revision &+ season.pass.xp &+ season.pass.owedXP : -1) {
            guard tabActive else { return }
            store.payOwedXP()
            rebuild()
        }
        .onAppear { season.refreshSeason(); store.syncMissions(); takeTab() }
        .onChange(of: store.appRequest) { _, _ in takeTab() }
    }

    private func rebuild() {
        guard let e = store.engine else { return }
        let premium: Bool = season.premiumClaimable(plus: ent.hasPlusPerks, founder: ent.isFounder)
        summary = GoalsSummary.make(e, pass: season.pass, today: season.today, premium: premium, login: login)
    }

    private func tabs(_ s: GoalsSummary) -> some View {
        MBSegmented(selection: $tab, items: GoalsTab.allCases, title: { (t: GoalsTab) -> String in t.rawValue },
                    style: .tabs, label: "Goals", identifier: { (t: GoalsTab) -> String in t.identifier }, badges: s.badges)
            .padding(.horizontal, MB.Space.page)
    }

    @ViewBuilder private func page(_ t: GoalsTab, _ s: GoalsSummary) -> some View {
        switch t {
        case .missions:
            MissionsPage(summary: s, flash: flash, folded: folded, settle: settle, openPass: { tab = .pass })
        case .pass:
            BattlePassPage(celebrated: { (m: ClaimMomentContent) in withAnimation(MBMotion.enter) { moment = m } },
                           upgrade: { showUpgrade = true })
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
