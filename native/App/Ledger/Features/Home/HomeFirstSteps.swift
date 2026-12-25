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
    var countText: String { "First steps, \(doneCount) of \(lines.count)" }

    static func plain(_ step: FirstSteps.Step) -> String {
        switch step {
        case .openBusiness: return "Pick a trade and see the full start-up cost."
        case .setPrice: return "Stay near the local price to sell well."
        case .nextDay: return "Run your business for one day."
        case .firstSale: return "A paying customer puts money in your account."
        case .hire: return "A worker lets you serve more customers."
        }
    }

    static func title(_ step: FirstSteps.Step) -> String { step == .setPrice ? "Choose what things cost" : step.title }

    static func make(_ e: GameEngine) -> HomeFirstStepsSummary? {
        guard e.firstStepsVisible else { return nil }
        return HomeFirstStepsSummary(lines: e.firstSteps, week: e.state.week)
    }
}

struct HomeFirstSteps: View {
    let summary: HomeFirstStepsSummary?
    let company: CompanyCardSummary?
    let look: PlayerLook
    @Environment(GameStore.self) private var store
    @State private var opened = false

    private var folded: Bool { summary.map { $0.pastOpening && $0.goal == nil } ?? false }

    var body: some View {
        VStack(spacing: MB.Space.m) {
            if let summary, opened {
                list(summary)
            } else if let summary, folded {
                fold(summary)
            } else {
                frame
                if let summary, let ready = summary.lines.first(where: { (l: FirstSteps.Line) -> Bool in l.ready }) { claimRow(ready) }
            }
        }
    }

    private var frame: some View {
        VStack(alignment: .leading, spacing: 0) {
            HomeFirstPicture(company: company)
            HomeFirstWords(summary: summary, opened: $opened)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(MBInk(MB.well))
        .clipShape(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(company == nil && summary?.goal == nil ? "empty-home" : "home-first-goal")
    }

    private func claimButton(_ line: FirstSteps.Line, id: String) -> some View {
        Button("Claim") {
            guard store.claimFirstStep(line.step) != nil else { return }
            MBHaptics.play(.rewardRise)
            MBSound.play(.reward)
        }
        .buttonStyle(MBSecondaryButtonStyle(size: .compact))
        .fixedSize()
        .accessibilityLabel("Claim " + line.title)
        .accessibilityIdentifier(id)
    }

    private func claimRow(_ ready: FirstSteps.Line) -> some View {
        HStack(spacing: MB.Space.m) {
            GoalLeadWell(icon: .check, color: MB.gain)
                .frame(width: MBRowMetrics.slot, height: MBRowMetrics.slot)
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text("Done: " + ready.title.prefix(1).lowercased() + ready.title.dropFirst()).mbText(.name, color: MB.ink)
                    .fixedSize(horizontal: false, vertical: true)
                FirstStepRewards(line: ready)
            }
            Spacer(minLength: MB.Space.s)
            claimButton(ready, id: "home-first-goal-claim")
        }
        .frame(minHeight: MB.Space.row)
    }

    private func listHeader(_ summary: HomeFirstStepsSummary, toggle: String) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Button {
                MBHaptics.play(.tick)
                withAnimation(MBMotion.enter) { opened.toggle() }
            } label: {
                HStack(spacing: MB.Space.s) {
                    Text(summary.countText).mbText(.cardTitle, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: MB.Space.s)
                    Text(toggle).mbText(.caption, color: MB.inkSoft)
                    MBIconView(.chevron, size: MB.Icon.s, color: MB.inkSoft).rotationEffect(.degrees(opened ? -90 : 90))
                }
                .frame(minHeight: MB.Space.touch)
                .contentShape(Rectangle())
            }
            .buttonStyle(MBPressStyle())
            .accessibilityLabel(summary.countText)
            .accessibilityHint(opened ? "Hides the steps" : "Shows all steps")
            .accessibilityIdentifier("home-first-steps-toggle")
            HStack(spacing: MB.Space.xs) {
                ForEach(Array(summary.lines.enumerated()), id: \.offset) { (i: Int, _: FirstSteps.Line) in
                    Capsule().fill(i < summary.doneCount ? look.accent : look.tile).frame(height: 6)
                }
            }
            .accessibilityHidden(true)
        }
    }

    private func list(_ summary: HomeFirstStepsSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            listHeader(summary, toggle: "Close")
            VStack(spacing: 0) {
                ForEach(Array(summary.lines.enumerated()), id: \.element.id) { (i: Int, line: FirstSteps.Line) in
                    if i > 0 { MBHairline() }
                    row(line, number: i + 1, current: line.step == summary.currentLine?.step)
                }
            }
            if let current = summary.currentLine { FirstStepAction(step: current.step) }
        }
        .padding(MB.Space.l)
        .background(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous).fill(MBInk(MB.well)))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("home-first-steps")
    }

    private func row(_ line: FirstSteps.Line, number: Int, current: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: MB.Space.m) {
            Group {
                if line.done {
                    MBIconView(.check, size: MB.Icon.s, color: MB.gain)
                } else {
                    Text("\(number)").mbText(.caption, color: current ? MB.brass : MB.inkFaint)
                }
            }
            .frame(width: MBRowMetrics.slot, height: MBRowMetrics.slot)
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(HomeFirstStepsSummary.title(line.step)).mbText(.name, color: current || line.ready ? MB.ink : MB.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
                if current {
                    Text(HomeFirstStepsSummary.plain(line.step)).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                    FirstStepRewards(line: line, lead: "You get")
                } else if line.ready {
                    FirstStepRewards(line: line)
                }
            }
            Spacer(minLength: MB.Space.s)
            if line.ready {
                claimButton(line, id: "claim-first-" + line.id)
            } else if line.claimed {
                Text("Claimed").mbText(.caption, color: MB.inkSoft)
            }
        }
        .padding(.vertical, MB.Space.s)
        .frame(minHeight: MB.Space.touch)
        .contentShape(Rectangle())
        .onTapGesture { if !line.done { store.openFirstStep(line.step) } }
        .accessibilityElement(children: .contain)
        .accessibilityValue(line.done ? "Done" : (current ? "Current" : "Later"))
        .accessibilityIdentifier("first-step-" + line.id)
    }

    private func fold(_ summary: HomeFirstStepsSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            listHeader(summary, toggle: "Open")
            if let next = summary.nextLine {
                HStack(spacing: MB.Space.m) {
                    GoalLeadWell(icon: next.ready ? .check : .flag, color: next.ready ? MB.gain : MB.brass)
                        .frame(width: MBRowMetrics.slot, height: MBRowMetrics.slot)
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text(summary.foldedText ?? next.title).mbText(.name, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                        FirstStepRewards(line: next, lead: next.ready ? "" : "You get")
                    }
                    Spacer(minLength: MB.Space.s)
                    if next.ready {
                        claimButton(next, id: "claim-first-" + next.id)
                    } else {
                        MBIconView(.chevron, size: MB.Icon.s, color: MB.inkFaint)
                    }
                }
                .frame(minHeight: MB.Space.touch)
                .contentShape(Rectangle())
                .onTapGesture { if !next.ready { store.openFirstStep(next.step) } }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("home-first-steps-next")
            }
        }
        .padding(MB.Space.l)
        .background(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous).fill(MBInk(MB.well)))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("home-first-steps")
    }
}

private struct HomeFirstWords: View {
    let summary: HomeFirstStepsSummary?
    @Binding var opened: Bool
    @Environment(GameStore.self) private var store
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            if let summary, let line = summary.goal {
                Button {
                    MBHaptics.play(.tick)
                    withAnimation(MBMotion.enter) { opened = true }
                } label: {
                    HStack(spacing: MB.Space.s) {
                        Text(summary.countText + " \u{203A}").mbText(.caption, color: MB.ink)
                        Spacer(minLength: MB.Space.s)
                        if !type.isAccessibilitySize { FirstStepRewards(line: line, lead: "You get") }
                    }
                    .frame(minHeight: MB.Space.touch)
                    .contentShape(Rectangle())
                }
                .buttonStyle(MBPressStyle())
                .accessibilityIdentifier("home-first-steps-toggle")
                Text(HomeFirstStepsSummary.title(line.step)).mbText(.momentTitle, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                Text(HomeFirstStepsSummary.plain(line.step)).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                FirstStepAction(step: line.step)
            } else {
                Text("Open a business").mbText(.momentTitle, color: MB.ink)
                Text(HomeFirstStepsSummary.plain(.openBusiness)).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                Button { store.push(.newCompany) } label: { Text("Start a business").frame(maxWidth: .infinity) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .coachAnchor(.startBusiness)
                    .accessibilityIdentifier("home-start-business")
            }
        }
        .padding(MB.Space.l)
    }
}

private struct FirstStepAction: View {
    let step: FirstSteps.Step
    @Environment(GameStore.self) private var store

    var body: some View {
        Button { store.runFirstStep(step) } label: { Text(step.action).frame(maxWidth: .infinity) }
            .buttonStyle(MBPrimaryButtonStyle(size: .large))
            .disabled(step.link == nil && (store.isDayTurning || store.isAdvancing))
            .coachAnchor(.startBusiness, enabled: step == .openBusiness)
            .accessibilityIdentifier(step == .openBusiness ? "home-start-business" : "home-first-goal-action")
    }
}

private struct HomeFirstPicture: View {
    let company: CompanyCardSummary?

    var body: some View {
        if let company {
            CompanyBackdrop(backdropID: company.backdropID, tradeID: company.identity.tradeID, still: true)
                .frame(maxWidth: .infinity)
                .frame(height: 84)
                .overlay { LookTone.scrimColour.color.opacity(0.45) }
                .overlay(alignment: .leading) {
                    HStack(spacing: MB.Space.m) {
                        LogoTile(logoID: company.logoID, tradeID: company.identity.tradeID, hue: company.hue, mark: company.styleMark, size: 46, still: true)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(company.name).mbText(.name, color: .white).lineLimit(2)
                            Text(company.kindLine).mbText(.caption, color: .white).lineLimit(1)
                        }
                        .mbPictureText()
                    }
                    .padding(MB.Space.m)
                }
                .clipped()
                .accessibilityElement(children: .combine)
        } else {
            MBArtCover(key: .painting("moment.gameover"), alignment: .center)
                .brightness(0.12)
                .frame(maxWidth: .infinity)
                .frame(height: 148)
                .clipped()
                .accessibilityHidden(true)
        }
    }
}

private struct FirstStepRewards: View {
    let line: FirstSteps.Line
    var lead: String = ""

    var body: some View {
        HStack(spacing: MB.Space.s) {
            if !lead.isEmpty { Text(lead).mbText(.caption, color: MB.inkSoft) }
            if line.gold > 0 { RewardChip(item: .gold(line.gold), text: "+\(line.gold) gold", size: 22, opensPreview: false) }
            RewardChip(item: .xp(line.xp), text: "+\(line.xp) XP", size: 22, opensPreview: false)
        }
    }
}
