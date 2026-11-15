import SwiftUI
import GameCore
import Countries
import Finance
import Businesses
import Simulation

// A small pill used for the supplier tabs and the scope choices.
struct SupplyPill: View {
    @Environment(\.outsidePalette) private var P
    var title: String
    var on: Bool
    var enabled: Bool = true
    var action: () -> Void

    var body: some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            Text(title.tidyText).textStyle(.caption, tint: on ? P.accent : P.inkSoft, weight: .medium).lineLimit(1)
                .padding(.horizontal, Theme.Space.m).frame(minHeight: 36)
                .background(Capsule().fill(on ? P.accent.opacity(0.18) : P.hairline))
        }
        .buttonStyle(.plain)
        .opacity(enabled ? 1 : 0.4)
        .disabled(!enabled)
    }
}

// Who supplies each input: one choice per company, shared by all companies, or shared along its chain.
struct GroupSupplierScope: View {
    @EnvironmentObject var store: GameStore
    @Environment(\.outsidePalette) private var P
    @State private var pending: PendingAction?
    var engine: GameEngine
    var companyID: Int?

    private enum Scope: String, CaseIterable { case own = "This company", all = "All companies", chain = "Chain" }

    var body: some View {
        Group {
            if let id = companyID { company(id) } else { everyone() }
        }
        .confirmAction($pending)
    }

    // MARK: All tab

    @ViewBuilder private func everyone() -> some View {
        let inputs = engine.groupSupplierInputs()
        if inputs.count > 0 {
            SupplySection(title: "Same supplier for all companies") {
                ForEach(Array(inputs.enumerated()), id: \.offset) { (n: Int, inp: (id: String, title: String)) in
                    if n > 0 { RowRule(inset: 0) }
                    sharedRow(inp.id, inp.title)
                }
            }
        }
    }

    @ViewBuilder private func sharedRow(_ input: String, _ title: String) -> some View {
        let rule = engine.groupSupplierRule(input: input)
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title.tidyText).textStyle(.headline)
                    if let r = rule {
                        let n: Int = r.plan.lines.filter { !$0.changes }.count
                        Text("\(r.providerName) \u{00B7} \(n) of \(r.plan.lines.count)" + (r.keepingOwn > 0 ? " \u{00B7} \(r.keepingOwn) own" : ""))
                            .textStyle(.caption, tint: P.inkSoft).lineLimit(2)
                    } else {
                        Text("Each company chooses").textStyle(.caption, tint: P.inkFaint)
                    }
                }
                Spacer(minLength: Theme.Space.s)
                Menu {
                    ForEach(engine.groupSupplierChoices(input: input)) { (c: ChainSupplierChoice) in
                        Button("\(c.name) \u{00B7} \(c.using + c.wouldSwitch) of \(c.total)") { confirmAll(input, title, c.name, c.change) }
                    }
                    if rule != nil {
                        Button("Each company chooses", role: .destructive) {
                            store.settle(store.act { $0.releaseGroupSupplier(input: input) }, "Each company chooses its own.", same: "Already set.")
                        }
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
        text += " A company can still pick its own in its tab."
        pending = PendingAction(title: "\(name) for all companies?", message: text, button: "Use for all") {
            let plan = store.act { $0.setGroupSupplier(input: input, to: change) }
            report(plan, name)
        }
    }

    private func report(_ plan: SupplyDeals.ChainPlan?, _ name: String) {
        guard let plan else { return }
        if plan.exceptions > 0 { Haptics.warning(); store.show("\(name) is shared. \(plan.changing) switched, \(plan.exceptions) keep their own.", tone: "warn") }
        else { Haptics.success(); store.show("\(name) is shared by all companies.", tone: "good") }
    }

    // MARK: Company tab

    @ViewBuilder private func company(_ id: Int) -> some View {
        let inputs = engine.supplierInputs(companyID: id)
        if inputs.isEmpty {
            Text("This company buys nothing from suppliers.").textStyle(.caption, tint: P.inkSoft)
        } else {
            SupplySection(title: "Supplier choice") {
                ForEach(Array(inputs.enumerated()), id: \.element.id) { (n: Int, inp: SupplierInput) in
                    if n > 0 { RowRule(inset: 0) }
                    inputRow(id, inp)
                }
            }
        }
    }

    private func chainID(_ companyID: Int) -> Int? {
        guard let ch = engine.chainOf(companyID: companyID) else { return nil }
        return ch["id"].int
    }

    private func scope(_ companyID: Int, _ inp: SupplierInput) -> Scope {
        if let c = chainID(companyID), SupplyDeals.chainRule(engine.state, chainID: c, input: inp.id) != nil { return .chain }
        if SupplyDeals.groupRule(engine.state, input: inp.id) != nil && !engine.groupSupplierKeepsOwn(companyID: companyID, input: inp.id) { return .all }
        return .own
    }

    @ViewBuilder private func inputRow(_ id: Int, _ inp: SupplierInput) -> some View {
        let cur: Scope = scope(id, inp)
        let franchised: Bool = inp.governedBy != nil && cur != .chain
        let change: SupplierSwitch? = inp.current?.change
        let chain: Int? = chainID(id)
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            HStack(alignment: .firstTextBaseline) {
                Text(inp.title.tidyText).textStyle(.headline)
                Spacer(minLength: Theme.Space.s)
                Text((inp.current?.name ?? "Not chosen").tidyText).textStyle(.caption, tint: P.inkSoft).lineLimit(1)
            }
            if franchised, let why = inp.governedBy {
                Text(why).textStyle(.caption, tint: P.inkFaint).fixedSize(horizontal: false, vertical: true)
            } else {
                HStack(spacing: Theme.Space.s) {
                    SupplyPill(title: Scope.own.rawValue, on: cur == .own) { pick(.own, id, inp, cur, change, chain) }
                    SupplyPill(title: Scope.all.rawValue, on: cur == .all, enabled: change != nil) { pick(.all, id, inp, cur, change, chain) }
                    if chain != nil {
                        SupplyPill(title: Scope.chain.rawValue, on: cur == .chain, enabled: change != nil) { pick(.chain, id, inp, cur, change, chain) }
                    }
                }
                if cur == .own { ownMenu(id, inp) }
                else { Text(cur == .all ? "Follows the supplier shared by all companies." : "Follows the chain's supplier.").textStyle(.caption, tint: P.inkFaint) }
            }
        }
        .padding(.vertical, Theme.Space.s)
    }

    @ViewBuilder private func ownMenu(_ id: Int, _ inp: SupplierInput) -> some View {
        let options: [SupplierOption] = inp.options.filter { !$0.isCurrent && $0.blocked == nil }
        if !options.isEmpty {
            Menu {
                ForEach(options) { (o: SupplierOption) in
                    Button(o.subtitle.isEmpty ? o.name : "\(o.name) \u{00B7} \(o.subtitle)") {
                        let r = store.act { $0.switchSupplier(companyID: id, input: inp.id, to: o.change) }
                        if r == .ok { Haptics.success(); store.show("\(o.name) now supplies \(inp.title.lowercased()).", tone: "good") }
                        else if r != nil { Haptics.warning(); store.show("That change is not possible now.", tone: "warn") }
                    }
                }
            } label: {
                Text("Choose another supplier")
            }
            .menuStyle(.button)
            .buttonStyle(TinyButtonStyle(tint: P.accent))
        }
    }

    private func pick(_ to: Scope, _ id: Int, _ inp: SupplierInput, _ from: Scope, _ change: SupplierSwitch?, _ chain: Int?) {
        if to == from { return }
        let name: String = inp.current?.name ?? "This supplier"
        switch to {
        case .own:
            if from == .all {
                store.settle(store.act { $0.setSupplierKeepsOwn(companyID: id, input: inp.id, own: true) }, "This company keeps its own.")
            } else if from == .chain, let c = chain {
                pending = PendingAction(title: "Release the chain's choice?", message: "Every store in the chain may then pick its own \(inp.title.lowercased()) supplier. They keep what they have now.", button: "Release") {
                    store.settle(store.act { $0.releaseChainSupplier(chainID: c, input: inp.id) }, "Each store chooses its own.")
                }
            }
        case .all:
            if from == .chain, let c = chain { _ = store.act { $0.releaseChainSupplier(chainID: c, input: inp.id) } }
            if SupplyDeals.groupRule(engine.state, input: inp.id) != nil {
                store.settle(store.act { $0.setSupplierKeepsOwn(companyID: id, input: inp.id, own: false) }, "Now follows the shared supplier.")
            } else if let ch = change {
                confirmAll(inp.id, inp.title, name, ch)
            }
        case .chain:
            guard let c = chain, let ch = change else { return }
            pending = PendingAction(title: "\(name) for the whole chain?", message: "Every store in the chain switches to \(name) where it can. Stores cannot pick another until you release it.", button: "Use for chain") {
                let plan = store.act { $0.setChainSupplier(chainID: c, input: inp.id, to: ch) }
                if let plan { Haptics.success(); store.show("\(name) is the chain's supplier. \(plan.changing) switched.", tone: "good") }
            }
        }
    }
}
