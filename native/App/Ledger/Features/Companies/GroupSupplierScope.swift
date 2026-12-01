import SwiftUI
import GameCore
import Countries
import Finance
import Businesses
import Simulation

struct SupplierScopeSummary: ScreenSummary {
    struct Choice: Equatable, Sendable, Identifiable {
        var id: String
        var name: String
        var subtitle: String
        var share: String
    }

    struct Row: Equatable, Sendable, Identifiable {
        var id: String
        var title: String
        var current: String?
        var hasRule: Bool
        var choices: [Choice]
    }

    var rows: [Row]

    @MainActor static func make(_ e: GameEngine) -> SupplierScopeSummary {
        let rows: [Row] = e.groupSupplierInputs().map { (inp: (id: String, title: String)) -> Row in
            let rule = e.groupSupplierRule(input: inp.id)
            let choices: [Choice] = usable(e, inp.id).map { (c: ChainSupplierChoice) -> Choice in
                Choice(id: c.name, name: c.name, subtitle: c.subtitle.replacingOccurrences(of: "Yours \u{00B7} ", with: ""), share: "\(c.using + c.wouldSwitch) of \(c.total)")
            }
            var current: String? = nil
            if let r = rule {
                let n: Int = r.plan.lines.filter { !$0.changes }.count
                current = "\(r.providerName) \u{00B7} \(n) of \(r.plan.lines.count)" + (r.keepingOwn > 0 ? " \u{00B7} \(r.keepingOwn) own" : "")
            }
            return Row(id: inp.id, title: inp.title.tidyText, current: current, hasRule: rule != nil, choices: choices)
        }
        return SupplierScopeSummary(rows: rows)
    }

    static func usable(_ e: GameEngine, _ input: String) -> [ChainSupplierChoice] {
        e.groupSupplierChoices(input: input).filter { (c: ChainSupplierChoice) -> Bool in
            if case .outside = c.change { return false }
            return true
        }
    }
}

struct GroupSupplierScope: View {
    @Environment(GameStore.self) var store
    @Binding var pending: PendingAction?
    var engine: GameEngine
    @State private var listing: SupplierScopeSummary.Row?
    @State private var picked: (input: String, title: String, name: String)?

    var body: some View {
        let sum: SupplierScopeSummary? = store.summary("supplierScope") { (e: GameEngine) -> SupplierScopeSummary in SupplierScopeSummary.make(e) }
        if let sum {
            if sum.rows.isEmpty {
                Text("Your companies buy nothing a shared supplier could cover.").mbText(.caption, color: MB.inkSoft)
            } else {
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    Text("One supplier for").mbText(.cardTitle, color: MB.inkBright)
                    MBRowStack {
                        ForEach(sum.rows) { (r: SupplierScopeSummary.Row) in sharedRow(r) }
                    }
                    .padding(.horizontal, MB.Space.l)
                    .mbCard()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .mbSheet(item: $listing, detent: .fit, onDismiss: {
                    if let p = picked { picked = nil; confirmAll(p.input, p.title, p.name) }
                }) { (r: SupplierScopeSummary.Row) in
                    MBRowStack {
                        ForEach(r.choices) { (c: SupplierScopeSummary.Choice) in
                            Button { MBHaptics.play(.tick); picked = (r.id, r.title, c.name); listing = nil } label: {
                                MBRow(title: c.name, subtitle: c.subtitle + " \u{00B7} " + c.share)
                            }
                            .buttonStyle(MBRowButtonStyle())
                        }
                    }
                    .mbSheetTitle(r.title)
                }
            }
        }
    }

    @ViewBuilder private func sharedRow(_ r: SupplierScopeSummary.Row) -> some View {
        let subtitle: String = r.current ?? (r.choices.isEmpty ? "No supplier of yours fits yet" : "Not shared yet")
        let row = MBRow(title: r.title, subtitle: subtitle,
                        trailing: { if !r.choices.isEmpty { Text(r.hasRule ? "Change" : "Set").mbText(.buttonS, color: MB.brass) } })
        if r.choices.isEmpty {
            row
        } else {
            Button { MBHaptics.play(.tick); listing = r } label: { row }
                .buttonStyle(MBRowButtonStyle())
                .accessibilityIdentifier("group-supply-set-\(r.id)")
        }
    }

    private func confirmAll(_ input: String, _ title: String, _ name: String) {
        guard let choice = SupplierScopeSummary.usable(engine, input).first(where: { (c: ChainSupplierChoice) -> Bool in c.name == name }) else { return }
        let change: SupplierSwitch = choice.change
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
        if plan.exceptions > 0 {
            MBHaptics.play(.refuse)
            store.show("\(name) is shared. \(plan.changing) switched, \(plan.exceptions) keep their own.", tone: "warn")
        } else {
            MBHaptics.play(.stamp)
            store.show("\(name) is shared by all companies.", tone: "good")
        }
    }
}
