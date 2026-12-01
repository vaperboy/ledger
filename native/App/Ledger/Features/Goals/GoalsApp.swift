import SwiftUI
import GameCore
import Simulation

struct GoalsApp: View {
    @Environment(GameStore.self) var store

    var body: some View {
        Group {
            if store.engine != nil { GoalsContent() } else { Color.clear }
        }
        .mbScreen(title: "Goals", accent: PhoneApp.season.mbAccent) { MBGoldPill(id: "goals") }
        .accessibilityIdentifier("goals-app")
    }
}

enum GoalsTab: String, CaseIterable, Hashable {
    case daily = "Daily", weekly = "Weekly", season = "Season", long = "Long-term"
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
                GoalsPassStrip(pass: s.pass)
                    .padding(.horizontal, MB.Space.l).padding(.top, MB.Space.xs).padding(.bottom, MB.Space.s)
                tabs(s)
                SegmentPager(items: GoalsTab.allCases, selection: $tab) { (t: GoalsTab) in
                    ScrollViewReader { (proxy: ScrollViewProxy) in
                        ScrollView {
                            page(t, s)
                                .padding(.horizontal, MB.Space.l).padding(.top, MB.Space.m).padding(.bottom, 40)
                                .frame(maxWidth: 760, alignment: .leading).frame(maxWidth: .infinity)
                        }
                        .scrollIndicators(.hidden)
                        .scrollBounceBehavior(.basedOnSize)
                        .onChange(of: focus) { _, _ in scrollToFocus(proxy) }
                        .onAppear { scrollToFocus(proxy) }
                    }
                }
            } else {
                Spacer()
            }
        }
        .overlay { MBRewardFlightLayer() }
        .task(id: store.revision &+ season.pass.xp) { rebuild() }
        .onAppear { season.refreshSeason(); store.syncMissions(); takeTab() }
        .onChange(of: store.appRequest) { _, _ in takeTab() }
    }

    private func rebuild() {
        guard let e = store.engine else { return }
        let premium: Bool = season.premiumOpen(plus: ent.isPlus, founder: ent.isFounder)
        summary = GoalsSummary.make(e, pass: season.pass, today: season.today, premium: premium, login: login)
    }

    private func tabs(_ s: GoalsSummary) -> some View {
        MBSegmented(selection: $tab, items: GoalsTab.allCases, title: { (t: GoalsTab) -> String in t.rawValue }, style: .tabs, label: "Goals")
            .overlay(alignment: .top) {
                HStack(spacing: 0) {
                    ForEach(GoalsTab.allCases, id: \.self) { (t: GoalsTab) in
                        ZStack(alignment: .topTrailing) {
                            Color.clear
                            if let n = s.badges[t], n > 0 { MBBadge(count: n).padding(.trailing, MB.Space.s) }
                        }
                    }
                }
                .allowsHitTesting(false)
            }
            .padding(.horizontal, MB.Space.l)
    }

    @ViewBuilder private func page(_ t: GoalsTab, _ s: GoalsSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            switch t {
            case .daily:
                MissionSection(title: "Today's missions", rows: s.daily, period: "today", flash: flash, folded: folded, settle: settle)
                StreaksCard(streaks: s.streaks)
            case .weekly:
                WeekPlanner(days: s.weekDays, current: store.engine?.state.day ?? 0)
                MissionSection(title: "This week's missions", rows: s.weekly, period: "this week", flash: flash, folded: folded, settle: settle)
            case .season:
                if let note = s.pass.note { MBStatusPill(text: note, state: .tight) }
                MissionSection(title: "This season's missions", rows: s.season, period: "this season", flash: flash, folded: folded, settle: settle)
            case .long:
                LongTermPage(summary: s, flash: flash, folded: folded, settle: settle)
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

    var body: some View {
        NavigationLink {
            SeasonView().mbScreen(title: "Season Pass", subtitle: "Tiers and rewards")
        } label: {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                    Text("Season Pass").mbText(.cardTitle)
                    Text("Season \(pass.seasonNumber)").mbText(.caption, color: MB.inkSoft)
                    Spacer(minLength: MB.Space.s)
                    if pass.open > 0 {
                        MBStatusPill(text: pass.open == 1 ? "1 reward ready" : "\(pass.open) rewards ready", state: .live)
                    } else {
                        Text(pass.daysLeft == 1 ? "Ends tomorrow" : "\(pass.daysLeft) days left").mbText(.caption, color: MB.inkSoft)
                    }
                }
                HStack(alignment: .firstTextBaseline) {
                    Text(pass.complete ? "All \(SeasonPass.tierCount) tiers reached" : "Tier \(pass.tier) of \(SeasonPass.tierCount)")
                        .mbText(.cardFigure).monospacedDigit()
                        .contentTransition(.numericText(value: Double(pass.tier)))
                    Spacer(minLength: MB.Space.s)
                    if !pass.complete {
                        Text("\(pass.xpIntoTier) / \(SeasonPass.xpPerTier) XP").mbText(.caption, color: MB.inkSoft).monospacedDigit()
                            .contentTransition(.numericText(value: Double(pass.xpIntoTier)))
                    }
                }
                rail
                if pass.nextTier > 0, let item = Unlockable(itemID: pass.nextItemID) {
                    HStack(spacing: MB.Space.s) {
                        RewardThumb(item: item, size: 30, opensPreview: false)
                            .id(pass.nextItemID)
                            .transition(.opacity.combined(with: .scale(scale: 0.8)))
                        Text("Next: \(pass.nextTitle) at tier \(pass.nextTier)").mbText(.caption, color: MB.inkSoft).lineLimit(1)
                    }
                }
            }
            .animation(MBMotion.roll, value: pass.tier)
            .animation(MBMotion.roll, value: pass.xpIntoTier)
            .animation(MBMotion.reward, value: pass.nextItemID)
            .mbCard()
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens the Season Pass")
        .accessibilityIdentifier("goals-pass")
    }

    private var rail: some View {
        GeometryReader { (g: GeometryProxy) in
            let w: CGFloat = g.size.width
            let x: CGFloat = max(6, min(w - 6, w * CGFloat(pass.tierProgress)))
            ZStack(alignment: .leading) {
                Capsule().fill(MB.well).overlay(Capsule().strokeBorder(MB.hair, lineWidth: MB.Stroke.hair)).frame(height: 6)
                Capsule().fill(MB.litBrass).frame(width: x, height: 6).shadow(color: MB.glowHot, radius: 4)
                Circle().fill(MB.litBrass).frame(width: 12, height: 12).position(x: x, y: g.size.height / 2)
            }
            .animation(MBMotion.enter, value: pass.tierProgress)
        }
        .frame(height: 12)
        .accessibilityHidden(true)
    }
}

struct MissionSection: View {
    let title: String
    let rows: [MissionCardSummary]
    let period: String
    let flash: String?
    let folded: [String: FoldedClaim]
    let settle: (String, FoldedClaim, [String: CGRect]) -> Void

    var body: some View {
        let shown: [MissionCardSummary] = rows.filter { (m: MissionCardSummary) -> Bool in !m.claimed || folded[m.id] != nil }
        let doneCount: Int = rows.filter { (m: MissionCardSummary) -> Bool in m.claimed && folded[m.id] == nil }.count
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(title).mbText(.overline, color: MB.inkFaint)
            if rows.isEmpty {
                Text("New missions appear once your first company is open.").mbText(.body, color: MB.inkSoft).mbCard()
            }
            ForEach(shown) { (m: MissionCardSummary) in
                MissionCard(summary: m, folded: folded[m.id], flash: flash == m.id, settle: settle)
                    .id(m.id)
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }
            if !rows.isEmpty { TallyCard(total: rows.count, done: doneCount, period: period, claimed: rows.filter { (m: MissionCardSummary) -> Bool in m.claimed && folded[m.id] == nil }.map { (m: MissionCardSummary) -> String in m.title }) }
        }
        .animation(MBMotion.enter, value: shown.map { (m: MissionCardSummary) -> String in m.id })
    }
}

func paidLine(_ c: RewardClaim, cash: String) -> String {
    var parts: [String] = ["Paid"]
    if c.xp > 0 { parts.append("+\(c.xp) XP") }
    if !cash.isEmpty { parts.append(cash) }
    if c.gold > 0 { parts.append("+\(c.gold) gold") }
    if c.xp == 0, c.gold == 0, cash.isEmpty { parts.append(c.title) }
    return parts.joined(separator: " · ")
}

struct MissionCard: View {
    @Environment(GameStore.self) var store
    @Environment(\.mbMotion) private var motion
    let summary: MissionCardSummary
    let folded: FoldedClaim?
    let flash: Bool
    let settle: (String, FoldedClaim, [String: CGRect]) -> Void
    @State private var chips: CGRect = .zero
    @State private var breathing = false

    var body: some View {
        Group {
            if let f = folded { foldedLine(f.claim) } else { card }
        }
        .animation(MBMotion.enter, value: folded != nil)
        .mbEdgeFlash(flash ? MB.brassHi : nil, radius: MB.Radius.card)
    }

    private var card: some View {
        HStack(alignment: .center, spacing: MB.Space.m) {
            MBRingGauge(value: summary.fraction, label: "Progress", tone: summary.done ? .gain : .brass, size: .s44,
                        centreText: "\(Int(saturating: (summary.fraction * 100).rounded()))%")
                .brightness(summary.ready && breathing && !motion.reduceMotion ? 0.12 : 0)
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text(summary.title).mbText(.name).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: MB.Space.m) {
                    RewardChip(item: .xp(summary.xp), text: "+\(summary.xp) XP", size: 26)
                    RewardChip(item: .cash(summary.cashText), text: summary.cashText, size: 26)
                    if summary.gold > 0 { RewardChip(item: .gold(summary.gold), text: "+\(summary.gold)", size: 26) }
                }
                .onGeometryChange(for: CGRect.self) { (p: GeometryProxy) -> CGRect in p.frame(in: .global) } action: { (r: CGRect) in chips = r }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if summary.ready {
                Button("Claim") { claim() }
                    .buttonStyle(MBPrimaryButtonStyle(size: .small))
                    .accessibilityLabel("Claim " + summary.title)
                    .accessibilityIdentifier("claim-mission-" + summary.id)
            }
        }
        .frame(minHeight: 84)
        .mbCard()
        .overlay { if summary.ready { RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).strokeBorder(MB.brassEdge, lineWidth: MB.Stroke.hair) } }
        .onAppear { startBreathing() }
        .onChange(of: summary.ready) { _, _ in startBreathing() }
        .accessibilityElement(children: .contain)
    }

    private func startBreathing() {
        guard summary.ready, !motion.reduceMotion else { breathing = false; return }
        withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) { breathing = true }
    }

    private func claim() {
        guard let c = store.claimMission(summary.entry) else { return }
        settle(summary.id, FoldedClaim(claim: c, line: nil), [c.id: chips])
    }

    private func foldedLine(_ c: RewardClaim) -> some View {
        Text(paidLine(c, cash: c.cash > 0 ? summary.cashText : ""))
            .mbText(.caption, color: MB.gain)
            .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
            .mbCard()
            .overlay(alignment: .topTrailing) {
                MBSeal(text: "Paid", feel: .stamp, cue: .stamp).mbSealLand(true).offset(x: -MB.Space.s, y: -MB.Space.s)
            }
            .accessibilityElement(children: .combine)
    }
}

struct GoalCard: View {
    @Environment(GameStore.self) var store
    @Environment(\.mbMotion) private var motion
    let line: GoalLineSummary
    let folded: FoldedClaim?
    let flash: Bool
    let settle: (String, FoldedClaim, [String: CGRect]) -> Void
    @State private var chips: CGRect = .zero

    private var opens: Bool { !line.link.isEmpty && line.claim == nil }

    var body: some View {
        Group {
            if let f = folded { foldedLine(f.claim) } else { card }
        }
        .animation(MBMotion.enter, value: folded != nil)
        .mbEdgeFlash(flash ? MB.brassHi : nil, radius: MB.Radius.card)
        .id(line.id)
    }

    private var card: some View {
        let ready: Bool = line.claim != nil
        return HStack(alignment: .center, spacing: MB.Space.m) {
            Button {
                guard opens else { return }
                _ = store.openLadderLink(line.link)
            } label: {
                HStack(alignment: .center, spacing: MB.Space.m) {
                    ring
                    VStack(alignment: .leading, spacing: MB.Space.xs) {
                        Text(line.title).mbText(.name, color: line.done && !ready ? MB.inkSoft : MB.ink).fixedSize(horizontal: false, vertical: true)
                        if !line.detail.isEmpty { Text(line.detail).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true) }
                        rewards
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if opens { MBIconView(.chevron, size: 14, color: MB.inkFaint) }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(MBPressStyle())
            .disabled(!opens)
            .accessibilityElement(children: .combine)
            if let c = line.claim {
                Button("Claim") { claim(c) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .small))
                    .accessibilityLabel("Claim " + line.title)
                    .accessibilityIdentifier("claim-" + c.id)
            }
        }
        .frame(minHeight: 84)
        .mbCard()
        .overlay { if ready { RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).strokeBorder(MB.brassEdge, lineWidth: MB.Stroke.hair) } }
    }

    @ViewBuilder private var ring: some View {
        if let p = line.progress {
            MBRingGauge(value: line.done ? 1 : p, label: "Progress", tone: line.done ? .gain : .brass, size: .s44,
                        centreText: "\(Int(saturating: ((line.done ? 1 : p) * 100).rounded()))%")
        } else if line.done {
            MBRingGauge(value: 1, label: "Done", tone: .gain, size: .s44, centreText: "100%")
        } else {
            Circle().strokeBorder(line.current ? MB.brass : MB.hair, lineWidth: MB.Stroke.gauge).frame(width: 44, height: 44).accessibilityHidden(true)
        }
    }

    @ViewBuilder private var rewards: some View {
        let item: Unlockable? = line.reward.isEmpty ? nil : Unlockable.goalReward(line.reward)
        if item != nil || !line.cashText.isEmpty {
            HStack(spacing: MB.Space.s) {
                if let item { RewardThumb(item: item, size: 28, opensPreview: false, dimmed: line.done && line.claim == nil) }
                if !line.reward.isEmpty { Text(line.reward).mbText(.caption, color: MB.brass).lineLimit(2) }
                if !line.cashText.isEmpty { Text(line.cashText).mbText(.caption, color: MB.brass).monospacedDigit() }
            }
            .onGeometryChange(for: CGRect.self) { (p: GeometryProxy) -> CGRect in p.frame(in: .global) } action: { (r: CGRect) in chips = r }
        }
    }

    private func claim(_ c: GoalClaims.Claimable) {
        guard let r = store.claimGoal(c.kind, id: c.goalID) else { return }
        settle(line.id, FoldedClaim(claim: r, line: line), [r.id: chips])
    }

    private func foldedLine(_ c: RewardClaim) -> some View {
        HStack(spacing: MB.Space.s) {
            Text(paidLine(c, cash: line.cashText)).mbText(.caption, color: MB.gain).lineLimit(2)
            Spacer(minLength: MB.Space.s)
            if let item = c.item {
                Button("Use now") { store.showReward(item) }
                    .buttonStyle(MBQuietButtonStyle(textOnly: true))
            }
        }
        .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
        .mbCard()
        .overlay(alignment: .topTrailing) {
            MBSeal(text: "Paid", feel: .stamp, cue: .stamp).mbSealLand(true).offset(x: -MB.Space.s, y: -MB.Space.s)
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

struct StreaksCard: View {
    let streaks: StreakSummary

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Streaks").mbText(.overline, color: MB.inkFaint)
            VStack(spacing: 0) {
                row(.flame, "Mission streak", streaks.missionNote, streaks.mission, risk: streaks.atRisk)
                row(.calendar, "Login streak", streaks.loginNote, streaks.login, risk: false)
                row(.play, "Play streak", "Days in a row you played.", streaks.play, risk: false)
            }
            .mbCard()
        }
    }

    private func row(_ icon: MBIcon, _ title: String, _ subtitle: String, _ count: Int, risk: Bool) -> some View {
        MBRow(title: title, subtitle: subtitle, leading: {
            ZStack {
                RoundedRectangle(cornerRadius: MB.Radius.thumb, style: .continuous).fill(MB.well)
                MBIconView(icon, size: 18, color: count > 0 ? MB.caution : MB.inkFaint)
            }
        }, trailing: {
            if risk { MBStatusPill(text: "At risk today", state: .tight) }
            else { Text(count == 1 ? "1 day" : "\(count) days").mbText(.rowFigure).monospacedDigit() }
        })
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

struct LongTermPage: View {
    @Environment(GameStore.self) var store
    @State private var showLadder = false
    @State private var careerOpen = false
    let summary: GoalsSummary
    let flash: String?
    let folded: [String: FoldedClaim]
    let settle: (String, FoldedClaim, [String: CGRect]) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            level
            if !summary.ladder.isEmpty {
                section("First steps", lines: summary.ladder)
            }
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("Career").mbText(.overline, color: MB.inkFaint)
                rank
                ForEach(merged(summary.career)) { (l: GoalLineSummary) in
                    GoalCard(line: l, folded: folded[l.id], flash: flash == l.id, settle: settle)
                }
                if !summary.careerDone.isEmpty { careerTally }
            }
            .animation(MBMotion.enter, value: summary.career.map { (l: GoalLineSummary) -> String in l.id })
        }
    }

    private func merged(_ lines: [GoalLineSummary]) -> [GoalLineSummary] {
        var out: [GoalLineSummary] = lines
        for (_, f) in folded {
            if let l = f.line, !out.contains(where: { (x: GoalLineSummary) -> Bool in x.id == l.id }), l.id.hasPrefix("career-") { out.append(l) }
        }
        return out
    }

    private func section(_ title: String, lines: [GoalLineSummary]) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(title).mbText(.overline, color: MB.inkFaint)
            ForEach(lines) { (l: GoalLineSummary) in
                GoalCard(line: l, folded: folded[l.id], flash: flash == l.id, settle: settle)
            }
        }
    }

    private var level: some View {
        let info: PlayerLevel.Info = summary.level
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Your level").mbText(.overline, color: MB.inkFaint)
            Button { showLadder = true } label: {
                HStack(spacing: MB.Space.m) {
                    MBRingGauge(value: info.progress, label: "Level progress", tone: .brass, size: .s64, centreText: "\(info.level)")
                    VStack(alignment: .leading, spacing: MB.Space.xs) {
                        Text("Level \(info.level)").mbText(.cardTitle).monospacedDigit()
                        Text(info.xpForNext == 0 ? "Max level" : "\(info.xpIntoLevel) / \(info.xpForNext) XP").mbText(.caption, color: MB.inkSoft).monospacedDigit()
                        if let e = store.engine { HomeNextUnlock(engine: e) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    MBIconView(.chevron, size: 14, color: MB.inkFaint)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(MBPressStyle())
            .mbCard()
            .accessibilityHint("Shows every level and what it unlocks")
            .accessibilityIdentifier("goals-level")
        }
        .modifier(LadderHost(show: $showLadder))
    }

    private var rank: some View {
        HStack(spacing: MB.Space.m) {
            MBRingGauge(value: summary.rank.progress, label: "Rank progress", tone: summary.rank.atTop ? .gain : .brass, size: .s64, centreText: summary.rank.percentText)
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text(summary.rank.title).mbText(.cardTitle)
                Text(summary.rank.nextLine).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .mbCard()
        .accessibilityElement(children: .combine)
    }

    private var careerTally: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { withAnimation(MBMotion.enter) { careerOpen.toggle() } } label: {
                HStack {
                    Text(summary.careerDone.count == 1 ? "1 career goal finished" : "\(summary.careerDone.count) career goals finished").mbText(.caption, color: MB.inkSoft)
                    Spacer(minLength: MB.Space.s)
                    MBIconView(.chevron, size: 14, color: MB.inkFaint).rotationEffect(.degrees(careerOpen ? 90 : 0))
                }
                .frame(minHeight: 64 - 2 * MB.Space.l)
                .contentShape(Rectangle())
            }
            .buttonStyle(MBPressStyle())
            if careerOpen {
                ForEach(summary.careerDone, id: \.self) { (t: String) in
                    MBRow(title: t, leading: { MBIconView(.check, size: 16, color: MB.gain) }, trailing: { EmptyView() })
                }
                .transition(.opacity)
            }
        }
        .mbCard()
    }
}

private struct LadderHost: ViewModifier {
    @Environment(GameStore.self) var store
    @Binding var show: Bool

    func body(content: Content) -> some View {
        if let e = store.engine { content.levelLadderPopup(isPresented: $show, engine: e) } else { content }
    }
}
