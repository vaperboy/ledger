import SwiftUI
import GameCore
import Countries
import Finance
import Businesses
import Simulation

struct GroupRewardMenu: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var personID: Int
    var name: String
    @State private var listing = false
    @State private var picked: Reward?
    @State private var confirming: Confirming?

    struct Reward: Identifiable, Equatable {
        var id: String
        var title: String
        var kind: StaffPromises.Kind
        var percent: Double = 0.05
        var expense: String = ""
        var workingPercent: Double = 100
    }

    private struct Confirming: Identifiable {
        let id = UUID()
        var reward: Reward
        var preview: GroupRewardPreview
    }

    private var rewards: [Reward] {
        var out: [Reward] = [
            Reward(id: "pay", title: "Pay review, 5 percent", kind: .salaryReview),
            Reward(id: "promote", title: "Promotion", kind: .promotion),
            Reward(id: "resp", title: "More responsibility", kind: .responsibility),
            Reward(id: "train", title: "Training", kind: .training),
        ]
        for item in StaffExpenses.all.prefix(4) {
            out.append(Reward(id: "exp:" + item.id, title: "Benefit: " + item.name, kind: .futureBenefits, expense: item.id))
        }
        let now: Double = GroupPeople.percent(engine.state, personID: personID)
        for p in [50.0, 80.0, 100.0] where abs(p - now) > 0.5 {
            out.append(Reward(id: "pct\(Int(p))", title: "Hours: \(Int(p)) percent", kind: .percentageChange, workingPercent: p))
        }
        return out
    }

    var body: some View {
        Button("Reward") { MBHaptics.play(.tick); listing = true }
            .buttonStyle(MBSecondaryButtonStyle(size: .small))
            .accessibilityIdentifier("group-reward")
            .mbSheet(isPresented: $listing, title: "Reward " + name, detent: .fit, onDismiss: {
                if let r = picked { picked = nil; confirm(r) }
            }) {
                MBRowStack {
                    ForEach(rewards) { (r: Reward) in
                        Button { MBHaptics.play(.tick); picked = r; listing = false } label: {
                            MBRow(title: r.title, subtitle: cost(r))
                        }
                        .buttonStyle(MBRowButtonStyle())
                    }
                }
            }
            .mbSheet(item: $confirming, detent: .fit) { (c: Confirming) in
                confirmBody(c)
            }
    }

    private func preview(_ r: Reward) -> GroupRewardPreview {
        engine.groupRewardPreview(personID: personID, kind: r.kind, percent: r.percent, expense: r.expense, workingPercent: r.workingPercent)
    }

    private func cost(_ r: Reward) -> String {
        let cur: Currency = engine.homeCurrency
        let pv: GroupRewardPreview = preview(r)
        if pv.oneOffCost > 0 { return "Costs \(cur.tidyShort(pv.oneOffCost)) once" }
        if pv.employerCostPerMonth != 0 { return "Costs \(cur.tidyShort(pv.employerCostPerMonth)) more a month" }
        return "No cost"
    }

    private func confirm(_ r: Reward) {
        confirming = Confirming(reward: r, preview: preview(r))
    }

    private func confirmBody(_ c: Confirming) -> some View {
        let cur: Currency = engine.homeCurrency
        let pv: GroupRewardPreview = c.preview
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            Text("\(c.reward.title) for \(name)?").mbText(.cardTitle, color: MB.inkBright)
            if pv.wageAfter != pv.wageBefore {
                HStack(spacing: MB.Space.m) {
                    MBMoney(amount: pv.wageBefore, currency: cur, role: .cardFigure)
                    MBIconView(.arrowRight, size: 16, color: MB.inkSoft)
                    MBMoney(amount: pv.wageAfter, currency: cur, role: .cardFigure)
                    Text("a month").mbText(.caption, color: MB.inkSoft)
                }
            }
            ForEach(pv.lines, id: \.self) { (l: String) in
                Text(l).mbText(.body, color: MB.ink).fixedSize(horizontal: false, vertical: true)
            }
            if pv.employerCostPerMonth != 0 {
                Text("Costs the group \(cur.tidyShort(pv.employerCostPerMonth)) more a month with employer charges.").mbText(.caption, color: MB.inkSoft)
            }
            if pv.oneOffCost > 0 {
                Text("Costs \(cur.tidyShort(pv.oneOffCost)) once, paid now.").mbText(.caption, color: MB.inkSoft)
            }
            Text("Any promise of this kind to \(name) counts as kept.").mbText(.caption, color: MB.inkSoft)
            Button("Do it") { MBHaptics.play(.tick); confirming = nil; run(c.reward, pv) }
                .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                .frame(maxWidth: .infinity)
            Button("Not now") { confirming = nil }
                .buttonStyle(MBQuietButtonStyle(role: .cancel, textOnly: true))
                .frame(maxWidth: .infinity)
        }
    }

    private func run(_ r: Reward, _ pv: GroupRewardPreview) {
        let pid = personID
        let current: Int = GroupPeople.level(engine.state, personID: pid)
        let ok: Bool?
        switch r.kind {
        case .salaryReview: ok = store.act { $0.groupRaise(personID: pid, percent: r.percent) }
        case .promotion: ok = store.act { $0.groupPromote(personID: pid) }
        case .responsibility: ok = store.act { $0.groupSetLevel(personID: pid, level: min(2, current + 1)) }
        case .training: ok = store.act { $0.groupTrain(personID: pid) }
        case .betterConditions, .futureBenefits: ok = store.act { $0.groupSetExpense(personID: pid, item: r.expense, on: true) }
        case .percentageChange: ok = store.act { $0.groupSetPercent(personID: pid, percent: r.workingPercent) }
        }
        let cur: Currency = engine.homeCurrency
        if ok == true {
            MBHaptics.play(.outcomeGood)
            MBSound.play(.outcomeGood)
            store.show("\(name) gets \(r.title). Wage now \(cur.tidyShort(pv.wageAfter)).", tone: "good")
        } else {
            MBHaptics.play(.refuse)
            let short: Double = pv.oneOffCost - Payments.liquid(engine.state)
            if pv.oneOffCost > 0 && short > 0 {
                store.show("Not enough cash: \(cur.tidyShort(short)) short.", tone: "warn")
            } else {
                store.show("\(name) already has this.", tone: "warn")
            }
        }
    }
}
