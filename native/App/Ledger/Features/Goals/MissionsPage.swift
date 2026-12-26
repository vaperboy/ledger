import SwiftUI
import GameCore
import Businesses
import Simulation

struct MissionsPage: View {
    @Environment(GameStore.self) var store
    @Environment(\.dynamicTypeSize) private var type
    let summary: GoalsSummary
    let flash: String?
    let folded: [String: FoldedClaim]
    let settle: (String, FoldedClaim, [String: CGRect]) -> Void
    let openPass: () -> Void
    @State private var showLevels = false

    private var onTop: String { NextUp.pick(summary, folded: folded).id }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            NextUpCard(summary: summary, folded: folded, settle: settle)
            level
            GoalsPassStrip(pass: summary.pass, open: openPass)
            MissionSection(title: "Today \u{00B7} " + summary.today.text, rows: summary.daily, onTop: onTop, period: "today", resets: .day, flash: flash, folded: folded, settle: settle)
            MissionSection(title: "Weekly goals \u{00B7} " + summary.thisWeek.text, rows: summary.weekly, onTop: onTop, period: "this week", resets: .week, flash: flash, folded: folded, settle: settle)
            WeekPlanner(days: summary.weekDays, current: store.engine?.state.day ?? 0)
            StreakCard(streak: summary.streak)
            steps
            LevelStrip(current: summary.level.level, open: { showLevels = true })
        }
        .mbSheet(isPresented: $showLevels, title: "Level map", detent: .page) {
            if let e = store.engine { LevelLadderView(engine: e) }
        }
    }

    private var level: some View {
        let info: PlayerLevel.Info = summary.level
        let layout: AnyLayout = type.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: MB.Space.m))
            : AnyLayout(HStackLayout(alignment: .center, spacing: MB.Space.l))
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            layout {
                MBRingGauge(value: info.progress, label: "Level progress", tone: .brass, size: .s64, centre: "\(info.level)")
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text("Level \(info.level)").mbText(.cardTitle).monospacedDigit()
                    Text(summary.rank.title).mbText(.name, color: MB.brass)
                    Text(summary.xpLine).mbText(.caption, color: MB.inkSoft).monospacedDigit().fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Text(summary.rank.nextLine).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            HomeNextUnlock(summary: summary.nextUnlock)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("goals-level")
    }

    @ViewBuilder private var steps: some View {
        let lines: [GoalLineSummary] = summary.ladder.filter { (l: GoalLineSummary) -> Bool in !(l.done && l.claim == nil) || folded[l.id] != nil }
        let ready: [GoalLineSummary] = summary.ladder.filter { (l: GoalLineSummary) -> Bool in l.claim != nil && folded[l.id] == nil }
        if !summary.ladder.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.gutter) {
                if !lines.isEmpty {
                    Text("Long-term \u{00B7} " + summary.firstSteps.text).mbText(.cardTitle).monospacedDigit().accessibilityAddTraits(.isHeader)
                    ForEach(Array(lines.filter { (l: GoalLineSummary) -> Bool in l.id != onTop }.enumerated()), id: \.element.id) { (i: Int, l: GoalLineSummary) in
                        LadderGoalRow(line: l, folded: folded[l.id], flash: flash == l.id, settle: settle)
                            .mbStagger(i)
                            .transition(.opacity.combined(with: .scale(scale: 0.9)))
                    }
                }
                if ready.count > 1 {
                    Button("Claim all \(ready.count)") { claimAll(ready) }
                        .buttonStyle(MBPrimaryButtonStyle(size: .large))
                        .accessibilityIdentifier("claim-all-steps")
                }
                GoalsFinishedCard(lines: summary.ladder.filter { (l: GoalLineSummary) -> Bool in l.done && l.claim == nil && folded[l.id] == nil },
                                  total: summary.ladder.count)
            }
            .animation(MBMotion.enter, value: lines.map { (l: GoalLineSummary) -> String in l.id })
        }
    }

    private func claimAll(_ ready: [GoalLineSummary]) {
        for l in ready {
            guard let c = l.claim, let r = store.claimGoal(id: c.goalID) else { continue }
            settle(l.id, FoldedClaim(claim: r, line: l), [r.id: GoalFrameBox.frames[l.id] ?? .zero])
        }
    }
}

struct LevelStrip: View {
    let current: Int
    let open: () -> Void

    private var shown: [Int] {
        let last: Int = min(PlayerLevel.maxLevel, max(current + 3, 5))
        return Array(max(1, last - 4)...last)
    }

    private var nextLine: String {
        for n in (current + 1)...max(current + 1, PlayerLevel.maxLevel) {
            if let u = LevelGates.unlocks(atLevel: n).first { return "Level \(n) opens " + u.title }
        }
        return "Every level unlock is open."
    }

    var body: some View {
        Button {
            MBHaptics.play(.tick)
            open()
        } label: {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                HStack(spacing: MB.Space.s) {
                    ForEach(shown, id: \.self) { (n: Int) in
                        Text("\(n)").mbText(.rowFigure, color: n == current ? MB.brass : (n < current ? MB.ink : MB.inkFaint)).monospacedDigit()
                            .frame(maxWidth: .infinity, minHeight: MB.Space.touch)
                            .background(Circle().strokeBorder(n == current ? MB.brass : MB.hair, lineWidth: MB.Stroke.rim))
                    }
                }
                HStack(spacing: MB.Space.s) {
                    Text(nextLine).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: MB.Space.s)
                    MBIconView(.chevron, size: 14, color: MB.inkFaint)
                }
            }
            .mbCard()
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Level \(current). " + nextLine)
        .accessibilityHint("Shows every level")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("goals-ladder")
    }
}
