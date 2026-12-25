import SwiftUI
import GameCore
import Businesses
import Simulation

struct GroupGoalsPage: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    @State private var picked: Set<YearGoalKind> = []
    @State private var planning = false

    var body: some View {
        let read: GroupYearGoalsRead? = store.memo("groupGoals") { (e: GameEngine) -> GroupYearGoalsRead in e.groupYearGoals() }
        let look: PlayerLook = PlayerLook.current(store)
        LookPage(title: pageTitle(read), detail: engine.groupName) {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                if let read {
                    if let result = read.result, !planning, read.picked.isEmpty {
                        over(result, read, look)
                    } else if !read.picked.isEmpty {
                        running(read, look)
                    } else if read.canPick {
                        choose(read, look)
                    } else {
                        Text("Goals for the year open when you run \(GroupYearGoals.minimumCompanies) companies.").mbText(.body, color: look.ink)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    quarter(look)
                }
            }
        }
        .onDisappear {
            if store.engine?.groupYearGoals().result?.seen == false {
                _ = store.act { (e: inout GameEngine) -> Void in e.markYearGoalResultSeen() }
            }
        }
    }

    private func pageTitle(_ read: GroupYearGoalsRead?) -> String {
        guard let read else { return "Goals" }
        if let result = read.result, !planning, read.picked.isEmpty { return "\(result.year) is over" }
        return "Goals for \(read.year)"
    }

    private func choose(_ read: GroupYearGoalsRead, _ look: PlayerLook) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            Text("What will \(engine.groupName) do in \(String(read.year))?").mbText(.cardTitle, color: look.ink).fixedSize(horizontal: false, vertical: true)
            Text("Pick \(GroupYearGoals.fewest) or \(GroupYearGoals.most). Goals you miss cost nothing.").mbText(.body, color: look.soft)
            ForEach(read.options) { (option: YearGoalOption) in card(option, look) }
            Button {
                set()
            } label: {
                Text(picked.count >= GroupYearGoals.fewest ? "Set these \(picked.count) goals" : "Pick \(GroupYearGoals.fewest) or \(GroupYearGoals.most)")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(MBPrimaryButtonStyle(size: .large))
            .disabled(picked.count < GroupYearGoals.fewest)
            .accessibilityIdentifier("goals-set")
        }
    }

    private func card(_ option: YearGoalOption, _ look: PlayerLook) -> some View {
        let on: Bool = picked.contains(option.kind)
        let reward: String = "Good name +\(option.kind.points)" + (option.unlockName.map { (n: String) -> String in ", \(n) logo" } ?? "")
        return Button {
            MBHaptics.play(.select)
            if on {
                picked.remove(option.kind)
            } else if picked.count < GroupYearGoals.most {
                picked.insert(option.kind)
            }
        } label: {
            HStack(alignment: .top, spacing: MB.Space.m) {
                ZStack {
                    RoundedRectangle(cornerRadius: MB.Radius.thumb, style: .continuous).strokeBorder(on ? look.accent : look.soft, lineWidth: 1.5)
                    if on {
                        RoundedRectangle(cornerRadius: MB.Radius.thumb, style: .continuous).fill(look.accent)
                        MBIconView(.check, size: MB.Icon.s, color: look.buttonInk)
                    }
                }
                .frame(width: 24, height: 24)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(option.title).mbText(.name, color: look.ink).multilineTextAlignment(.leading)
                    Text(option.detail).mbText(.caption, color: look.soft).multilineTextAlignment(.leading)
                    Text(reward).mbText(.caption, color: look.accent).multilineTextAlignment(.leading)
                    if option.boardAsks {
                        Text("Board asks").mbText(.caption, color: look.ink).padding(.horizontal, MB.Space.s)
                            .background(Capsule().strokeBorder(look.line, lineWidth: 1))
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(MB.Space.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous).fill(look.tile))
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityAddTraits(on ? [.isSelected] : [])
        .accessibilityIdentifier("goal-" + option.kind.rawValue)
    }

    private func running(_ read: GroupYearGoalsRead, _ look: PlayerLook) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Set for \(String(read.year)). Goals you miss cost nothing.").mbText(.body, color: look.soft).padding(.bottom, MB.Space.s)
            ForEach(read.picked) { (goal: YearGoalRecord) in
                line(goal.title, "Good name +\(goal.kind.points)", "Open", look.soft, look)
                    .accessibilityIdentifier("goal-running-" + goal.kind.rawValue)
            }
        }
    }

    private func over(_ result: YearGoalResult, _ read: GroupYearGoalsRead, _ look: PlayerLook) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            MBArt(HeadOfficeWords.picture(desks: 40))
                .frame(height: 150)
                .frame(maxWidth: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous))
                .accessibilityHidden(true)
            Text("\(result.reached) of \(result.goals.count) goals reached").mbText(.cardTitle, color: look.ink)
            VStack(spacing: 0) {
                ForEach(result.goals) { (goal: YearGoalRecord) in
                    line(goal.title, goal.done ? "Good name +\(goal.kind.points)" : "Cost nothing", goal.done ? "Done" : "Missed", goal.done ? look.gain : look.soft, look)
                }
            }
            if !result.unlocked.isEmpty {
                Text("You unlocked").mbText(.name, color: look.ink)
                ForEach(result.unlocked, id: \.self) { (id: String) in
                    HStack(spacing: MB.Space.m) {
                        if let art = TradeArt.logo(id) {
                            MBArt(art, contentMode: .fit).frame(width: 48, height: 48).accessibilityHidden(true)
                        }
                        Text("\(LogoCatalogue.logo(id)?.name ?? id) logo for your signs").mbText(.body, color: look.ink)
                        Spacer(minLength: 0)
                    }
                    .padding(MB.Space.m)
                    .background(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous).fill(look.tile))
                }
            }
            if result.points > 0 {
                Text("Your good name went up \(result.points) points in every company.").mbText(.body, color: look.ink).fixedSize(horizontal: false, vertical: true)
            }
            if read.canPick {
                Button {
                    MBHaptics.play(.tick)
                    planning = true
                } label: {
                    Text("Pick goals for \(String(read.year))").frame(maxWidth: .infinity)
                }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .accessibilityIdentifier("goals-next-year")
            }
        }
    }

    private func line(_ title: String, _ detail: String, _ state: String, _ color: Color, _ look: PlayerLook) -> some View {
        HStack(spacing: MB.Space.m) {
            VStack(alignment: .leading, spacing: 0) {
                Text(title).mbText(.name, color: look.ink).multilineTextAlignment(.leading)
                Text(detail).mbText(.caption, color: look.soft)
            }
            Spacer(minLength: MB.Space.s)
            Text(state).mbText(.name, color: color)
        }
        .frame(maxWidth: .infinity, minHeight: MB.Space.row)
        .overlay(alignment: .bottom) { Rectangle().fill(look.line).frame(height: 1) }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func quarter(_ look: PlayerLook) -> some View {
        let targets: [ReviewTarget] = engine.reviewTargets
        if !targets.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text("This quarter, " + engine.reviewTargetsLabel).mbText(.name, color: look.ink)
                ForEach(targets) { (t: ReviewTarget) in
                    Text(t.title + ": " + t.goalText).mbText(.caption, color: look.soft).fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.top, MB.Space.m)
            .accessibilityElement(children: .combine)
        }
    }

    private func set() {
        let kinds: [YearGoalKind] = Array(picked)
        let done: Bool = store.act { (e: inout GameEngine) -> Bool in e.setYearGoals(kinds) } ?? false
        if done {
            MBHaptics.play(.sealThud)
            planning = false
            picked = []
        }
    }
}
