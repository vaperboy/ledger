import SwiftUI
import GameCore
import Simulation

struct GoalsApp: View {
    @Environment(GameStore.self) var store

    var body: some View {
        Group {
            if store.engine != nil { GoalsContent() } else { Color.clear }
        }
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
    @ObservedObject private var season = SeasonModel.shared
    @ObservedObject private var login = StreakModel.shared
    @State private var summary: GoalsSummary?
    @State private var tab: GoalsTab = .daily
    @State private var focus: String?
    @State private var flash: String?
    @State private var folded: [String: FoldedClaim] = [:]

    var body: some View {
        VStack(spacing: 0) {
            if let s = summary {
                if tab != .season {
                    GoalsPassStrip(pass: s.pass, open: { tab = .season })
                        .padding(.horizontal, MB.Space.l).padding(.top, MB.Space.xs).padding(.bottom, MB.Space.s)
                }
                tabs(s)
                MBPager(items: GoalsTab.allCases, selection: $tab) { (t: GoalsTab) in
                    ScrollViewReader { (proxy: ScrollViewProxy) in
                        ScrollView {
                            page(t, s)
                                .padding(.horizontal, MB.Space.l).padding(.top, MB.Space.m).padding(.bottom, MB.Space.xxl + MB.Space.xl)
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
            .padding(.horizontal, MB.Space.l)
    }

    @ViewBuilder private func page(_ t: GoalsTab, _ s: GoalsSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            switch t {
            case .daily:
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

struct GoalsPassStrip: View {
    let pass: PassStripSummary
    let open: () -> Void

    var body: some View {
        Button {
            MBHaptics.play(.tick)
            open()
        } label: {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                HStack(spacing: MB.Space.m) {
                    GoalLeadWell(icon: .crown, color: MB.brass).frame(width: MBRowMetrics.slot, height: MBRowMetrics.slot)
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text("Season pass").mbText(.name)
                        Text(passLine).mbText(.caption, color: MB.inkSoft).monospacedDigit().fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: MB.Space.s)
                    if pass.open > 0 { MBStatusPill(text: pass.open == 1 ? "1 ready" : "\(pass.open) ready", state: .live) }
                    MBIconView(.chevron, size: 14, color: MB.inkFaint)
                }
                if !pass.complete { MBProgressBar(fraction: pass.tierProgress, tint: MB.brass, height: 4) }
            }
            .animation(MBMotion.roll, value: pass.tier)
            .mbCard()
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens the Season tab")
        .accessibilityIdentifier("goals-pass")
    }

    private var passLine: String {
        let tier: String = pass.complete ? "All \(SeasonPass.tierCount) tiers reached" : "Tier \(pass.tier) of \(SeasonPass.tierCount)"
        return tier + " \u{00B7} " + (pass.daysLeft == 1 ? "1 day left" : "\(pass.daysLeft) days left")
    }
}

struct MissionSection: View {
    @Environment(GameStore.self) var store
    let title: String
    let rows: [MissionCardSummary]
    let period: String
    let flash: String?
    let folded: [String: FoldedClaim]
    let settle: (String, FoldedClaim, [String: CGRect]) -> Void

    var body: some View {
        let shown: [MissionCardSummary] = rows.filter { (m: MissionCardSummary) -> Bool in !m.claimed || folded[m.id] != nil }
        let ready: [MissionCardSummary] = rows.filter { (m: MissionCardSummary) -> Bool in m.ready && folded[m.id] == nil }
        let doneCount: Int = rows.filter { (m: MissionCardSummary) -> Bool in m.claimed && folded[m.id] == nil }.count
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(title).mbText(.overline, color: MB.inkFaint)
            if rows.isEmpty {
                Text("New goals appear once your first company is open.").mbText(.body, color: MB.inkSoft).frame(maxWidth: .infinity, alignment: .leading).mbCard()
            } else if !shown.isEmpty {
                GoalCardList(ids: shown.map { (m: MissionCardSummary) -> String in m.id }) { (id: String) in
                    if let m = shown.first(where: { (x: MissionCardSummary) -> Bool in x.id == id }) {
                        MissionRow(summary: m, folded: folded[m.id], flash: flash == m.id, settle: settle)
                            .transition(.opacity)
                    }
                }
            }
            if ready.count > 1 {
                Button("Claim all \(ready.count)") { claimAll(ready) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .accessibilityIdentifier("claim-all-" + period.replacingOccurrences(of: " ", with: "-"))
                    .transition(.opacity)
            }
            if !rows.isEmpty { TallyCard(total: rows.count, done: doneCount, period: period, claimed: rows.filter { (m: MissionCardSummary) -> Bool in m.claimed && folded[m.id] == nil }.map { (m: MissionCardSummary) -> String in m.title }) }
        }
        .animation(MBMotion.enter, value: shown.map { (m: MissionCardSummary) -> String in m.id })
        .animation(MBMotion.enter, value: ready.count)
    }

    private func claimAll(_ ready: [MissionCardSummary]) {
        for m in ready {
            guard let c = store.claimMission(m.entry) else { continue }
            settle(m.id, FoldedClaim(claim: c, line: nil), [c.id: GoalFrameBox.frames[m.id] ?? .zero])
        }
    }
}

struct TallyCard: View {
    let total: Int
    let done: Int
    let period: String
    let claimed: [String]
    @State private var open = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                guard !claimed.isEmpty else { return }
                withAnimation(MBMotion.enter) { open.toggle() }
            } label: {
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    MBTermCapsules(total: total, done: done)
                    Text("\(done) of \(total) done \(period)").mbText(.caption, color: MB.inkSoft).monospacedDigit()
                        .contentTransition(.numericText(value: Double(done)))
                        .animation(MBMotion.roll, value: done)
                }
                .frame(maxWidth: .infinity, minHeight: 64 - 2 * MB.Space.l, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(MBPressStyle())
            if open {
                ForEach(claimed, id: \.self) { (t: String) in
                    MBRow(title: t, leading: { MBIconView(.check, size: 16, color: MB.gain) }, trailing: { EmptyView() })
                }
                .transition(.opacity)
            }
        }
        .mbCard()
        .accessibilityIdentifier("goals-tally")
    }
}

struct StreakCard: View {
    let streak: StreakSummary

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Streak").mbText(.overline, color: MB.inkFaint)
            MBRow(title: "Days in a row", subtitle: streak.note, leading: {
                ZStack {
                    RoundedRectangle(cornerRadius: MB.Radius.thumb, style: .continuous).fill(MB.well)
                    MBIconView(.flame, size: 18, color: streak.days > 0 ? MB.caution : MB.inkFaint)
                }
            }, trailing: {
                Text(streak.days == 1 ? "1 day" : "\(streak.days) days").mbText(.rowFigure).monospacedDigit()
            })
            .mbCard()
        }
    }
}

struct WeekPlanner: View {
    let days: [Double?]
    let current: Int

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("This week").mbText(.cardTitle)
            MBBarSlots(values: days, labels: ["M", "T", "W", "T", "F", "S", "S"], currentIndex: current, spoken: "Days played this week")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }
}
