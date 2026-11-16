import SwiftUI
import GameCore
import Countries
import Finance
import Businesses
import Simulation

// "Same supplier for every company": one row per input, each with the one supplier all companies follow.
struct GroupSupplierScope: View {
    @EnvironmentObject var store: GameStore
    @Environment(\.outsidePalette) private var P
    @Binding var pending: PendingAction?
    var engine: GameEngine

    var body: some View {
        let inputs = engine.groupSupplierInputs()
        if inputs.isEmpty {
            Text("Your companies buy nothing a shared supplier could cover.").textStyle(.caption, tint: P.inkSoft)
        } else {
            SupplySection(title: "One supplier for") {
                ForEach(Array(inputs.enumerated()), id: \.offset) { (n: Int, inp: (id: String, title: String)) in
                    if n > 0 { RowRule(inset: 0) }
                    sharedRow(inp.id, inp.title)
                }
            }
        }
    }

    private func sharedRow(_ input: String, _ title: String) -> some View {
        let rule = engine.groupSupplierRule(input: input)
        // Only your own companies can be shared by all; computer-run suppliers are never offered.
        let choices: [ChainSupplierChoice] = engine.groupSupplierChoices(input: input).filter { (c: ChainSupplierChoice) -> Bool in
            switch c.change {
            case .ownCompany, .businessCustomer: return true
            default: return false
            }
        }
        return HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title.tidyText).textStyle(.headline)
                if let r = rule {
                    let n: Int = r.plan.lines.filter { !$0.changes }.count
                    Text("\(r.providerName) \u{00B7} \(n) of \(r.plan.lines.count)" + (r.keepingOwn > 0 ? " \u{00B7} \(r.keepingOwn) own" : ""))
                        .textStyle(.caption, tint: P.inkSoft).lineLimit(2)
                } else {
                    Text(choices.isEmpty ? "No supplier of yours fits yet" : "Not shared yet").textStyle(.caption, tint: P.inkFaint)
                }
            }
            Spacer(minLength: Theme.Space.s)
            if !choices.isEmpty {
                Menu {
                    ForEach(choices) { (c: ChainSupplierChoice) in
                        Button("\(c.name) \u{00B7} \(c.subtitle.replacingOccurrences(of: "Yours \u{00B7} ", with: "")) \u{00B7} \(c.using + c.wouldSwitch) of \(c.total)") { confirmAll(input, title, c.name, c.change) }
                    }
                } label: {
                    Text(rule == nil ? "Set" : "Change")
                }
                .menuStyle(.button)
                .buttonStyle(TinyButtonStyle(tint: P.accent))
            }
        }
        .padding(.vertical, Theme.Space.s)
    }

    private func confirmAll(_ input: String, _ title: String, _ name: String, _ change: SupplierSwitch) {
        let plan = engine.groupSupplierPlan(input: input, to: change)
        let kept = plan.lines.filter { $0.changes && $0.reason != nil }.count
        var text = "\(plan.changing) switch to \(name)."
        if kept > 0 { text += " \(kept) cannot and keep their own." }
        pending = PendingAction(title: "\(name) for every company?", message: text, button: "Use for all") {
            let plan = store.act { $0.setGroupSupplier(input: input, to: change) }
            report(plan, name)
        }
    }

    private func report(_ plan: SupplyDeals.ChainPlan?, _ name: String) {
        guard let plan else { return }
        if plan.exceptions > 0 { Haptics.warning(); store.show("\(name) is shared. \(plan.changing) switched, \(plan.exceptions) keep their own.", tone: "warn") }
        else { Haptics.success(); store.show("\(name) is shared by all companies.", tone: "good") }
    }
}
