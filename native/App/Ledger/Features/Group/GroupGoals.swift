import SwiftUI
import GameCore
import Businesses
import Simulation

enum GoalWords {
    static func detail(_ option: YearGoalOption, money: (Double) -> String) -> String {
        guard option.kind == .profit, option.from > 0 else { return option.detail }
        return "From \(money(option.from)) to \(money(option.target)) in the year"
    }

    static func running(_ kind: YearGoalKind, _ p: YearGoalProgress, money: (Double) -> String) -> String {
        let now: Int = Int(p.now)
        let target: Int = Int(p.target)
        switch kind {
        case .chain: return p.fraction >= 1 ? "A gap is closed now" : "No gap closed yet"
        case .profit: return money(p.now) + " of " + money(p.target) + " this year"
        case .noLosers: return "\(now) of \(target) companies are making money"
        case .country: return p.fraction >= 1 ? "You are in a new country" : "No new country yet"
        case .grow: return "You run \(now) of \(target) companies"
        case .directors: return "\(now) of \(target) seats filled"
        }
    }

    static func ended(_ goal: YearGoalRecord, money: (Double) -> String) -> String {
        guard let got = goal.got else { return goal.done ? "Good name +\(goal.kind.points)" : "Cost nothing" }
        let count: Int = Int(got)
        switch goal.kind {
        case .chain: return count == 0 ? "No gaps left" : (count == 1 ? "1 gap still open" : "\(count) gaps still open")
        case .profit: return "You got to \(money(got)) of \(money(goal.target))"
        case .noLosers: return count == 0 ? "Every company made money" : "\(count) lost money"
        case .country: return count == 1 ? "You work in 1 other country" : "You work in \(count) other countries"
        case .grow: return "You run \(count) of \(Int(goal.target)) companies"
        case .directors: return "\(count) of \(Int(goal.target)) seats filled"
        }
    }
}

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
        let words: String = GoalWords.detail(option) { (v: Double) -> String in engine.homeCurrency.compact(v) }
        let reward: String = "Good name +\(option.kind.points)" + (option.trophyWon || !LaterFeatures.offers(.trophiesAndCollections) ? "" : ", a trophy")
            + (option.unlockName.map { (n: String) -> String in ", \(n) logo" } ?? "")
        return Button {
            MBHaptics.play(.select)
            if on {
                picked.remove(option.kind)
            } else if picked.count < GroupYearGoals.most {
                picked.insert(option.kind)
            }
        } label: {
            HStack(alignment: .top, spacing: MB.Space.m) {
                PickMark(on: on, look: look)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: MB.Space.s) { heading(option, look) }
                        VStack(alignment: .leading, spacing: MB.Space.xxs) { heading(option, look) }
                    }
                    Text(words).mbText(.caption, color: look.soft).multilineTextAlignment(.leading)
                    Text(reward).mbText(.caption, color: look.accent).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
            }
            .padding(MB.Space.card)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous).fill(look.tile))
            .overlay(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous).strokeBorder(on ? look.accent : Color.clear, lineWidth: 1.5))
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityAddTraits(on ? [.isSelected] : [])
        .accessibilityIdentifier("goal-" + option.kind.rawValue)
    }

    @ViewBuilder private func heading(_ option: YearGoalOption, _ look: PlayerLook) -> some View {
        Text(option.title).mbText(.name, color: look.ink).multilineTextAlignment(.leading)
        if option.boardAsks {
            Text("Board asks").mbText(.caption, color: look.ink).padding(.horizontal, MB.Space.s)
                .background(Capsule().fill(look.line))
        }
    }

    private func running(_ read: GroupYearGoalsRead, _ look: PlayerLook) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Set for \(String(read.year)). Goals you miss cost nothing.").mbText(.body, color: look.soft).padding(.bottom, MB.Space.s)
            GameDaysLabel(GameDaysWords.count(read.daysLeft) + " left", color: look.soft, identifier: "goals-year-days-left")
                .padding(.bottom, MB.Space.s)
            ForEach(read.picked) { (goal: YearGoalRecord) in
                runningLine(goal, read.progress[goal.id], look)
                    .accessibilityIdentifier("goal-running-" + goal.kind.rawValue)
            }
        }
    }

    private func runningLine(_ goal: YearGoalRecord, _ progress: YearGoalProgress?, _ look: PlayerLook) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(goal.title).mbText(.name, color: look.ink).multilineTextAlignment(.leading)
            if let progress {
                Text(GoalWords.running(goal.kind, progress) { (v: Double) -> String in engine.homeCurrency.compact(v) })
                    .mbText(.caption, color: look.ink).monospacedDigit().fixedSize(horizontal: false, vertical: true)
                MBProgressBar(fraction: progress.fraction, tint: look.accent, height: 8)
            }
            Text("Good name +\(goal.kind.points)").mbText(.caption, color: look.soft)
        }
        .padding(.vertical, MB.Space.s)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) { Rectangle().fill(look.line).frame(height: 1) }
        .accessibilityElement(children: .combine)
    }

    private func over(_ result: YearGoalResult, _ read: GroupYearGoalsRead, _ look: PlayerLook) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            MBArt(.painting("moment.awards"))
                .frame(height: 200)
                .frame(maxWidth: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous))
                .accessibilityHidden(true)
            Text("\(result.reached) of \(result.goals.count) goals reached").mbText(.cardTitle, color: look.ink)
            VStack(spacing: 0) {
                ForEach(result.goals) { (goal: YearGoalRecord) in
                    line(goal.title, GoalWords.ended(goal) { (v: Double) -> String in engine.homeCurrency.compact(v) },
                         goal.done ? "Done" : "Missed", goal.done ? look.gain : look.loss, look, mark: goal.done ? .check : .close)
                }
            }
            let trophies: [YearGoalRecord] = LaterFeatures.offers(.trophiesAndCollections) ? result.goals.filter(\.done) : []
            if !trophies.isEmpty || !result.unlocked.isEmpty {
                Text("You unlocked").mbText(.name, color: look.ink)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: MB.Space.s, alignment: .top), GridItem(.flexible(), alignment: .top)], alignment: .leading, spacing: MB.Space.s) {
                    ForEach(trophies) { (goal: YearGoalRecord) in
                        NicheCell(picture: .trophy(key: ArtLibrary.trophyKey(id: goal.kind.trophyID, group: "legacy")), name: "Trophy",
                                  plate: String(result.year), rarity: nil, isNew: true, locked: false)
                    }
                    ForEach(result.unlocked, id: \.self) { (id: String) in
                        VStack(alignment: .leading, spacing: MB.Space.xs) {
                            if let art = TradeArt.logo(id) {
                                MBArt(art, contentMode: .fit).frame(width: 48, height: 48).accessibilityHidden(true)
                            }
                            Text("\(LogoCatalogue.logo(id)?.name ?? id) logo").mbText(.name, color: look.ink)
                            Text("For your signs").mbText(.caption, color: look.soft)
                        }
                        .padding(MB.Space.m)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous).fill(look.tile))
                        .accessibilityElement(children: .combine)
                    }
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

    private func line(_ title: String, _ detail: String, _ state: String, _ color: Color, _ look: PlayerLook, mark: MBIcon? = nil) -> some View {
        HStack(spacing: MB.Space.m) {
            if let mark {
                MBIconView(mark, size: MB.Icon.s, color: color)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(color.opacity(0.18)))
            }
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
