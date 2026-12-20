import SwiftUI
import Simulation

struct HomeFirstStepsSummary: Equatable, Sendable {
    var lines: [FirstSteps.Line]

    var doneCount: Int { lines.filter { (l: FirstSteps.Line) -> Bool in l.done }.count }
    var pastOpening: Bool {
        lines.contains { (l: FirstSteps.Line) -> Bool in l.step == .openBusiness && l.done }
    }
    var nextLine: FirstSteps.Line? {
        lines.first { (l: FirstSteps.Line) -> Bool in l.ready } ?? lines.first { (l: FirstSteps.Line) -> Bool in !l.done }
    }
    var pillText: String { "\(doneCount) of \(lines.count)" }

    static func make(_ e: GameEngine) -> HomeFirstStepsSummary? {
        guard e.firstStepsVisible else { return nil }
        return HomeFirstStepsSummary(lines: e.firstSteps)
    }
}

struct HomeFirstStepsCard: View {
    let summary: HomeFirstStepsSummary
    @Environment(GameStore.self) private var store
    @State private var opened = false

    private var collapsed: Bool { summary.pastOpening && !opened }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            header
            if collapsed {
                if let next = summary.nextLine { Text(next.title).mbText(.caption, color: MB.inkSoft).lineLimit(2) }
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

    private var titleRow: some View {
        HStack(spacing: MB.Space.s) {
            Text("First steps").mbText(.cardTitle, color: MB.ink)
            Spacer(minLength: MB.Space.s)
            MBStatusPill(text: summary.pillText, state: .live)
        }
    }

    @ViewBuilder
    private var header: some View {
        if summary.pastOpening {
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
        GoalRowFrame(title: line.title, titleDim: line.claimed) {
            GoalLeadWell(icon: line.done ? .check : .flag, color: line.done ? MB.gain : MB.brass)
        } rewards: {
            if !line.claimed {
                HStack(spacing: MB.Space.m) {
                    RewardChip(item: .xp(line.xp), text: "+\(line.xp) XP", size: 22, opensPreview: false)
                    if line.gold > 0 { RewardChip(item: .gold(line.gold), text: "+\(line.gold)", size: 22, opensPreview: false) }
                }
            }
        } action: {
            if line.ready {
                Button("Claim") {
                    guard store.claimFirstStep(line.step) != nil else { return }
                    MBHaptics.play(.rewardRise)
                    MBSound.play(.reward)
                }
                .buttonStyle(MBPrimaryButtonStyle(size: .compact))
                .accessibilityLabel("Claim " + line.title)
                .accessibilityIdentifier("claim-first-" + line.id)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { if !line.done { store.openFirstStep(line.step) } }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("first-step-" + line.id)
    }
}
