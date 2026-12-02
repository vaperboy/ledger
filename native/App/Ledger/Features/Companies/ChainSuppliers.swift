import SwiftUI
import GameCore
import Countries
import Finance
import Businesses
import Simulation

struct ChainSupplyOverview: View {
    @Environment(GameStore.self) var store
    @State private var pending: PendingAction?
    var engine: GameEngine
    var summary: Chains.Summary
    var currency: Currency

    private struct Entry { var storeID: Int; var store: String; var provider: String }
    private struct Row: Identifiable {
        var id: String
        var title: String
        var byStore: [Entry]
        var usual: String
        var usualCount: Int
        var exceptions: [Entry] { byStore.filter { $0.provider != usual } }
    }

    private func rows() -> [Row] {
        var order: [String] = []
        var titles: [String: String] = [:]
        var by: [String: [Entry]] = [:]
        for st in summary.stores where st.status.isLive {
            for p in engine.supplierCurrentProviders(companyID: st.id) {
                if titles[p.inputID] == nil { order.append(p.inputID); titles[p.inputID] = p.title }
                by[p.inputID, default: []].append(Entry(storeID: st.id, store: st.name, provider: p.provider))
            }
        }
        return order.map { id in
            let list = by[id] ?? []
            let counts = Dictionary(grouping: list, by: { $0.provider }).mapValues { $0.count }
            let top = counts.max { $0.value < $1.value || ($0.value == $1.value && $0.key > $1.key) }
            return Row(id: id, title: titles[id] ?? id, byStore: list, usual: top?.key ?? "", usualCount: top?.value ?? 0)
        }
    }

    var body: some View {
        let all = rows()
        let ids = Set(summary.stores.map { $0.id })
        let links = engine.supplyLinks().filter { ids.contains($0.buyerID) || ids.contains($0.supplierID) }
        let rules = engine.chainSupplierRules(chainID: summary.id)
        Group {
            if !all.isEmpty {
                MoreBlock(title: "Suppliers", card: false, trailing: { Text("\(links.count) from your own").mbText(.caption, color: MB.inkFaint) }) {
                    VStack(alignment: .leading, spacing: MB.Space.m) {
                        InfoLine("Usual provider per input, and the stores that differ.", title: "Chain suppliers",
                                 full: "Set a chain rule to make one provider the choice for every store the chain governs. Without a rule each store chooses its own. A board agreement can set goods for every company.", tint: MB.inkSoft)
                        ForEach(rules) { rule in ruleBlock(rule) }
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(Array(all.enumerated()), id: \.element.id) { n, r in
                                if n > 0 || !rules.isEmpty { Hairline() }
                                inputRow(r)
                            }
                        }
                        setRuleMenu(all)
                        ForEach(links, id: \.id) { l in
                            let buyer = engine.state.company(l.buyerID)?.name ?? "Store"
                            let supplier = engine.state.company(l.supplierID)?.name ?? "Supplier"
                            let kindName: String = IntercompanySupply.kind(l.kindID)?.name ?? l.kindID
                            let sub: String = "\(kindName) · \(IntercompanySupply.modeName(l.mode)) · \(Int(saturating: (l.lastShare * 100).rounded()))% delivered"
                            let yearly: String = currency.tidyShort(l.lastSpend * l.lastShare * l.lastPriceFactor * 52) + " / yr"
                            NavigationLink(value: CompanyRoute.companyAt(l.buyerID, .operations)) {
                                GroupLinkRow(title: "\(supplier) → \(buyer)", sub: sub, trailing: yearly, subTint: l.lastShare < 0.9 ? MB.loss : MB.inkFaint)
                            }.buttonStyle(MBPressStyle())
                            .overlay(alignment: .top) { Hairline() }
                        }
                    }
                }
        }
        }
        .mbConfirm($pending)
    }

    private func inputRow(_ r: Row) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            SupplierRow(name: r.usual, detail: r.title.tidyMoney, value: "\(r.usualCount) of \(r.byStore.count)", valueNote: "stores")
            ForEach(Array(r.exceptions.prefix(8)), id: \.storeID) { x in
                NavigationLink(value: CompanyRoute.companyAt(x.storeID, .operations)) {
                    GroupLinkRow(title: x.store, sub: "Exception: \(x.provider)", subTint: MB.caution)
                }.buttonStyle(MBPressStyle())
            }
            if r.exceptions.count > 8 { Text("and \(r.exceptions.count - 8) more stores differ").mbText(.caption, color: MB.inkFaint) }
        }
        .padding(.bottom, r.exceptions.isEmpty ? 0 : MB.Space.s)
    }

    @ViewBuilder private func ruleBlock(_ rule: ChainSupplierRule) -> some View {
        let following = rule.plan.lines.filter { !$0.changes && !$0.free }.count
        let kept = rule.plan.lines.filter { $0.changes && $0.reason != nil && !$0.free }
        let free = rule.plan.lines.filter { $0.free }
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text("Chain rule · \(rule.title)").mbText(.caption, color: MB.inkFaint)
                    Text(rule.providerName).mbText(.body, color: MB.ink)
                }
                Spacer(minLength: 8)
                Chip(text: "Mandatory", tint: MB.brass)
            }
            Text("\(following) of \(rule.plan.lines.count) stores follow it" + (kept.isEmpty ? "" : "; \(kept.count) keep their own") + (free.isEmpty ? "" : "; \(free.count) franchised decide themselves") + ".")
                .mbText(.caption, color: kept.isEmpty ? MB.inkFaint : MB.caution).fixedSize(horizontal: false, vertical: true)
            ForEach(kept.prefix(8)) { l in
                NavigationLink(value: CompanyRoute.companyAt(l.storeID, .operations)) {
                    GroupLinkRow(title: l.storeName, sub: "Keeps its own, locked by the rule: \(l.reason ?? "")", subTint: MB.caution)
                }.buttonStyle(MBPressStyle())
            }
            HStack(spacing: MB.Space.m) {
                if !kept.isEmpty || rule.plan.changing > 0 {
                    Button("Try the stores that differ again") {
                        let r = store.act { $0.setChainSupplier(chainID: summary.id, input: rule.input, to: rule.change) }
                        report(r, rule.providerName)
                    }.buttonStyle(TinyButtonStyle(tint: MB.brass))
                }
                Button("Each store decides") {
                    pending = PendingAction(title: "Release the \(rule.title.lowercased()) rule?", message: "The chain no longer fixes this input. Every store keeps the provider it has now and may change it on its own.", button: "Release") {
                        store.settle(store.act { $0.releaseChainSupplier(chainID: summary.id, input: rule.input) }, "Each store now decides its own \(rule.title.lowercased()).", same: "Each store already decides its own \(rule.title.lowercased()).")
                    }
                }.buttonStyle(TinyButtonStyle(tint: MB.inkSoft))
                Spacer(minLength: 0)
            }
        }
    }

    @ViewBuilder private func setRuleMenu(_ rows: [Row]) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Set a chain-wide provider").mbText(.caption, color: MB.inkSoft)
            ForEach(rows) { r in
                VStack(alignment: .leading, spacing: MB.Space.xs) {
                    Text(r.title).mbText(.body, color: MB.ink)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: MB.Space.xs) {
                            ForEach(engine.chainSupplierChoices(chainID: summary.id, input: r.id)) { c in
                                MBChip(title: "\(c.name) · \(c.using + c.wouldSwitch) of \(c.total) stores can" + (c.cannot > 0 ? ", \(c.cannot) cannot" : "")) { confirmRule(r, c) }
                            }
                        }
                    }
                }
            }
        }
    }

    private func confirmRule(_ r: Row, _ c: ChainSupplierChoice) {
        let plan = engine.chainSupplierPlan(chainID: summary.id, input: r.id, to: c.change)
        var lines: [String] = ["\(r.title): \(c.name) for every store the chain governs.",
                     "\(plan.changing) store\(plan.changing == 1 ? "" : "s") will switch; \(plan.lines.filter { !$0.changes && !$0.free }.count) already use it."]
        for l in plan.lines where l.changes && l.reason != nil && !l.free { lines.append("\(l.storeName) cannot and keeps its own: \(l.reason ?? "")") }
        let franchised = plan.lines.filter { $0.free }.count
        if franchised > 0 { lines.append("\(franchised) franchised unit\(franchised == 1 ? "" : "s") are not bound: their agreement does not cover this.") }
        lines.append("The rule is mandatory: stores cannot choose another provider for this input until you release it. Prices and terms are each store's own, from its own relationship and size.")
        pending = PendingAction(title: "Make \(c.name) the chain's choice?", message: lines.joined(separator: "\n"), button: "Set chain rule") {
            let result = store.act { $0.setChainSupplier(chainID: summary.id, input: r.id, to: c.change) }
            report(result, c.name)
        }
    }

    private func report(_ plan: SupplyDeals.ChainPlan?, _ name: String) {
        guard let plan else { store.show("Nothing changed.", tone: "warn"); return }
        if plan.exceptions > 0 { MBHaptics.play(.refuse); store.show("\(name) is the rule. \(plan.changing) switched, \(plan.exceptions) keep their own (see the list).", tone: "warn") }
        else { store.show("\(name) is the rule for all the stores it governs.", tone: "good") }
    }
}
