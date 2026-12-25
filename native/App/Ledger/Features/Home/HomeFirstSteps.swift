import SwiftUI
import Simulation

struct HomeFirstStepsSummary: Equatable, Sendable {
    var lines: [FirstSteps.Line]
    var week: Int = 0

    static let earlyWeeks = 4

    var doneCount: Int { lines.filter { (l: FirstSteps.Line) -> Bool in l.done }.count }
    var pastOpening: Bool {
        lines.contains { (l: FirstSteps.Line) -> Bool in l.step == .openBusiness && l.done }
    }
    var currentLine: FirstSteps.Line? { lines.first { (l: FirstSteps.Line) -> Bool in !l.done } }
    var nextLine: FirstSteps.Line? {
        lines.first { (l: FirstSteps.Line) -> Bool in l.ready } ?? currentLine
    }
    var goal: FirstSteps.Line? { week < Self.earlyWeeks ? currentLine : nil }
    var asksForFirstBusiness: Bool { goal?.step == .openBusiness }
    var foldedText: String? {
        guard let next = nextLine else { return nil }
        return next.ready ? "Reward ready: " + next.title : next.title
    }
    var fraction: Double { lines.isEmpty ? 0 : Double(doneCount) / Double(lines.count) }
    var progressText: String { "\(doneCount) of \(lines.count) steps" }
    var pillText: String { "\(doneCount) of \(lines.count)" }

    static func make(_ e: GameEngine) -> HomeFirstStepsSummary? {
        guard e.firstStepsVisible else { return nil }
        return HomeFirstStepsSummary(lines: e.firstSteps, week: e.state.week)
    }
}

struct HomeFirstGoalCard: View {
    let summary: HomeFirstStepsSummary
    let line: FirstSteps.Line
    @Environment(GameStore.self) private var store

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Your first goal").mbText(.overline, color: MB.brass)
            Text(line.title).mbText(.cardTitle, color: MB.ink).fixedSize(horizontal: false, vertical: true)
            Text(line.step.why).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            MBProgressBar(fraction: summary.fraction, tint: MB.brass, height: 8)
            Text(summary.progressText).mbText(.caption, color: MB.inkSoft).monospacedDigit()
            if let ready = summary.lines.first(where: { (l: FirstSteps.Line) -> Bool in l.ready }) { claimRow(ready) }
            Button(line.step.action) { store.runFirstStep(line.step) }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .disabled(line.step.link == nil && (store.isDayTurning || store.isAdvancing))
                .coachAnchor(.startBusiness, enabled: line.step == .openBusiness)
                .accessibilityIdentifier(line.step == .openBusiness ? "home-start-business" : "home-first-goal-action")
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbGlassPanel()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("home-first-goal")
    }

    private func claimRow(_ ready: FirstSteps.Line) -> some View {
        HStack(spacing: MB.Space.m) {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text("Done: " + ready.title).mbText(.name, color: MB.gain).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: MB.Space.m) {
                    RewardChip(item: .xp(ready.xp), text: "+\(ready.xp) XP", size: 22, opensPreview: false)
                    if ready.gold > 0 { RewardChip(item: .gold(ready.gold), text: "+\(ready.gold) gold", size: 22, opensPreview: false) }
                }
            }
            Spacer(minLength: MB.Space.s)
            Button("Claim") {
                guard store.claimFirstStep(ready.step) != nil else { return }
                MBHaptics.play(.rewardRise)
                MBSound.play(.reward)
            }
            .buttonStyle(MBSecondaryButtonStyle(size: .compact))
            .accessibilityLabel("Claim " + ready.title)
            .accessibilityIdentifier("home-first-goal-claim")
        }
    }
}

struct HomeFirstStepsCard: View {
    let summary: HomeFirstStepsSummary
    @Environment(GameStore.self) private var store
    @State private var opened = false

    private var folds: Bool { summary.pastOpening && summary.goal == nil }
    private var collapsed: Bool { folds && !opened }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            header
            MBProgressBar(fraction: summary.fraction, tint: MB.brass, height: 8)
            if collapsed {
                if let next = summary.nextLine { peek(next) }
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(summary.lines.enumerated()), id: \.element.id) { (i: Int, line: FirstSteps.Line) in
                        if i > 0 { MBHairline() }
                        row(line)
                    }
                }
            }
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbGlassPanel()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("home-first-steps")
    }

    private func peek(_ line: FirstSteps.Line) -> some View {
        HStack(spacing: MB.Space.m) {
            GoalLeadWell(icon: line.ready ? .check : .flag, color: line.ready ? MB.gain : MB.brass)
                .frame(width: MBRowMetrics.slot, height: MBRowMetrics.slot)
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(summary.foldedText ?? line.title).mbText(.name).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: MB.Space.m) {
                    RewardChip(item: .xp(line.xp), text: "+\(line.xp) XP", size: 22, opensPreview: false)
                    if line.gold > 0 { RewardChip(item: .gold(line.gold), text: "+\(line.gold) gold", size: 22, opensPreview: false) }
                }
            }
            Spacer(minLength: 0)
        }
        .frame(minHeight: MB.Space.touch)
        .contentShape(Rectangle())
        .onTapGesture { if line.ready { opened = true } else { store.openFirstStep(line.step) } }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("home-first-steps-next")
    }

    private var titleRow: some View {
        HStack(spacing: MB.Space.s) {
            Text("First steps").mbText(.cardTitle, color: MB.ink)
            Spacer(minLength: MB.Space.s)
            MBStatusPill(text: summary.pillText, state: .live)
        }
    }

    @ViewBuilder
    private var header: some View {
        if folds {
            Button {
                MBHaptics.play(.tick)
                withAnimation(MBMotion.enter) { opened.toggle() }
            } label: {
                titleRow.frame(minHeight: MB.Space.touch).contentShape(Rectangle())
            }
            .buttonStyle(MBPressStyle())
            .accessibilityLabel("First steps, " + summary.pillText)
            .accessibilityHint(collapsed ? "Shows all steps" : "Hides the steps")
            .accessibilityIdentifier("home-first-steps-toggle")
        } else {
            titleRow
        }
    }

    private func row(_ line: FirstSteps.Line) -> some View {
        let current: Bool = line.step == summary.currentLine?.step
        return GoalRowFrame(title: line.title, titleDim: line.claimed || (!line.done && !current)) {
            GoalLeadWell(icon: line.done ? .check : .flag, color: line.done ? MB.gain : (current ? MB.brass : MB.inkFaint))
        } rewards: {
            if !line.claimed {
                HStack(spacing: MB.Space.m) {
                    RewardChip(item: .xp(line.xp), text: "+\(line.xp) XP", size: 22, opensPreview: false)
                    if line.gold > 0 { RewardChip(item: .gold(line.gold), text: "+\(line.gold) gold", size: 22, opensPreview: false) }
                }
            }
        } action: {
            if line.ready {
                Button("Claim") {
                    guard store.claimFirstStep(line.step) != nil else { return }
                    MBHaptics.play(.rewardRise)
                    MBSound.play(.reward)
                }
                .buttonStyle(MBSecondaryButtonStyle(size: .compact))
                .accessibilityLabel("Claim " + line.title)
                .accessibilityIdentifier("claim-first-" + line.id)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { if !line.done { store.openFirstStep(line.step) } }
        .accessibilityElement(children: .contain)
        .accessibilityValue(line.done ? "Done" : (current ? "Current" : "Later"))
        .accessibilityIdentifier("first-step-" + line.id)
    }
}
