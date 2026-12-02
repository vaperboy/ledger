import SwiftUI
import GameCore
import Countries
import Finance
import Businesses
import Simulation

struct ChainSupplyRowsSummary: ScreenSummary {
    struct Entry: Equatable, Sendable { var storeID: Int; var store: String; var provider: String }
    struct Row: Equatable, Sendable, Identifiable {
        var id: String
        var title: String
        var byStore: [Entry]
        var usual: String
        var usualCount: Int
        var exceptions: [Entry] { byStore.filter { $0.provider != usual } }
    }
    struct LinkRow: Equatable, Sendable, Identifiable {
        var id: Int
        var buyerID: Int
        var title: String
        var detail: String
        var share: Double
        var yearly: Double
    }

    var rows: [Row]
    var links: [LinkRow]

    static func make(_ e: GameEngine, chainID: Int) -> ChainSupplyRowsSummary {
        guard let summary = e.chainSummary(id: chainID) else { return ChainSupplyRowsSummary(rows: [], links: []) }
        var order: [String] = []
        var titles: [String: String] = [:]
        var by: [String: [Entry]] = [:]
        for st in summary.stores where st.status.isLive {
            for p in e.supplierCurrentProviders(companyID: st.id) {
                if titles[p.inputID] == nil { order.append(p.inputID); titles[p.inputID] = p.title }
                by[p.inputID, default: []].append(Entry(storeID: st.id, store: st.name, provider: p.provider))
            }
        }
        let rows: [Row] = order.map { id in
            let list = by[id] ?? []
            let counts = Dictionary(grouping: list, by: { $0.provider }).mapValues { $0.count }
            let top = counts.max { $0.value < $1.value || ($0.value == $1.value && $0.key > $1.key) }
            return Row(id: id, title: titles[id] ?? id, byStore: list, usual: top?.key ?? "", usualCount: top?.value ?? 0)
        }
        let ids = Set(summary.stores.map { $0.id })
        let links: [LinkRow] = e.supplyLinks().filter { ids.contains($0.buyerID) || ids.contains($0.supplierID) }.map { l in
            let buyer = e.state.company(l.buyerID)?.name ?? "Store"
            let supplier = e.state.company(l.supplierID)?.name ?? "Supplier"
            let kindName: String = IntercompanySupply.kind(l.kindID)?.name ?? l.kindID
            return LinkRow(id: l.id, buyerID: l.buyerID, title: "\(supplier) → \(buyer)", detail: "\(kindName) · \(IntercompanySupply.modeName(l.mode))",
                           share: l.lastShare, yearly: l.lastSpend * l.lastShare * l.lastPriceFactor * 52)
        }
        return ChainSupplyRowsSummary(rows: rows, links: links)
    }
}

struct ChainSupplyOverview: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var summary: Chains.Summary
    var currency: Currency
    var onRuleChanged: () -> Void = {}
    @State private var pending: PendingAction?
    @State private var picking = false
    @State private var pickedInput: String?

    private var data: ChainSupplyRowsSummary? { store.summary("chainSupply.\(summary.id)") { e in ChainSupplyRowsSummary.make(e, chainID: summary.id) } }

    var body: some View {
        let rows = data?.rows ?? []
        let links = data?.links ?? []
        let rules = engine.chainSupplierRules(chainID: summary.id)
        VStack(alignment: .leading, spacing: MB.Space.m) {
            if !rows.isEmpty {
                HStack {
                    Text("Suppliers").mbText(.cardTitle, color: MB.ink)
                    Spacer()
                    Text("\(links.count) from your own").mbText(.caption, color: MB.inkFaint)
                }
                ForEach(rules) { rule in ruleBlock(rule) }
                ForEach(rows) { r in inputRow(r, stores: summary.stores.count) }
                Button("Set a chain supplier") { pickedInput = nil; picking = true }
                    .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                if links.isEmpty {
                    Text("None of your companies supply these stores. Wholesale covers the rest at a higher price.").mbText(.caption, color: MB.inkSoft)
                }
                ForEach(links) { l in
                    Button { MBHaptics.play(.tick); store.push(.companyAt(l.buyerID, .operations)) } label: {
                        MBRow(title: l.title, subtitle: l.detail, trailing: {
                            VStack(alignment: .trailing, spacing: MB.Space.xxs) {
                                MBStatusPill(text: "\(Int(saturating: (l.share * 100).rounded()))% delivered", state: l.share >= 0.9 ? .ok : .tight)
                                Text(currency.short(l.yearly) + " / yr").mbText(.rowFigure, color: MB.ink).monospacedDigit()
                            }
                        })
                    }
                    .buttonStyle(MBRowButtonStyle())
                }
            }
        }
        .padding(rows.isEmpty ? 0 : MB.Space.l)
        .mbCard()
        .opacity(rows.isEmpty ? 0 : 1)
        .mbConfirm($pending)
        .mbSheet(isPresented: $picking, title: "Set a chain supplier", detent: .fit) {
            pickSheet(rows)
        }
    }

    @ViewBuilder private func pickSheet(_ rows: [ChainSupplyRowsSummary.Row]) -> some View {
        ZStack(alignment: .topLeading) {
            if let input = pickedInput, let r = rows.first(where: { $0.id == input }) {
                VStack(alignment: .leading, spacing: 0) {
                    Button { withAnimation(MBMotion.enter) { pickedInput = nil } } label: {
                        MBRow(title: r.title, subtitle: "Choose the supplier") { MBIconView(.back, size: 18, color: MB.brass) }
                    }
                    .buttonStyle(MBRowButtonStyle())
                    ForEach(engine.chainSupplierChoices(chainID: summary.id, input: r.id)) { c in
                        Button { picking = false; confirmRule(r, c) } label: {
                            MBRow(title: c.name, subtitle: "\(c.using + c.wouldSwitch) of \(c.total) stores can" + (c.cannot > 0 ? ", \(c.cannot) cannot" : ""), chevron: true)
                        }
                        .buttonStyle(MBRowButtonStyle())
                    }
                }
                .transition(.asymmetric(insertion: .offset(x: 12).combined(with: .opacity), removal: .offset(x: -12).combined(with: .opacity)))
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(rows) { r in
                        Button { withAnimation(MBMotion.enter) { pickedInput = r.id } } label: {
                            MBRow(title: r.title, subtitle: "Usual: \(r.usual)", chevron: true)
                        }
                        .buttonStyle(MBRowButtonStyle())
                    }
                }
                .transition(.asymmetric(insertion: .offset(x: -12).combined(with: .opacity), removal: .offset(x: 12).combined(with: .opacity)))
            }
        }
    }

    private func inputRow(_ r: ChainSupplyRowsSummary.Row, stores: Int) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            MBRow(title: r.title, subtitle: "Usual: \(r.usual) · \(r.usualCount) of \(r.byStore.count) stores")
            ForEach(Array(r.exceptions.prefix(8)), id: \.storeID) { x in
                Button { MBHaptics.play(.tick); store.push(.companyAt(x.storeID, .operations)) } label: {
                    MBRow(title: x.store, subtitle: "Exception: \(x.provider)", chevron: true) {
                        MBIconView(.warning, size: 16, color: MB.caution)
                    }
                }
                .buttonStyle(MBRowButtonStyle())
            }
            if r.exceptions.count > 8 { Text("and \(r.exceptions.count - 8) more").mbText(.caption, color: MB.inkFaint) }
        }
    }

    @ViewBuilder private func ruleBlock(_ rule: ChainSupplierRule) -> some View {
        let following = rule.plan.lines.filter { !$0.changes && !$0.free }.count
        let kept = rule.plan.lines.filter { $0.changes && $0.reason != nil && !$0.free }
        let free = rule.plan.lines.filter { $0.free }
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            MBRow(title: rule.providerName, subtitle: "Chain rule · \(rule.title)", trailing: {
                MBStatusPill(text: "Mandatory", state: .live)
            })
            Text("\(following) of \(rule.plan.lines.count) stores follow it" + (kept.isEmpty ? "" : "; \(kept.count) keep their own") + (free.isEmpty ? "" : "; \(free.count) franchised decide themselves") + ".")
                .mbText(.caption, color: kept.isEmpty ? MB.inkFaint : MB.caution).fixedSize(horizontal: false, vertical: true)
            ForEach(kept.prefix(8)) { l in
                Button { MBHaptics.play(.tick); store.push(.companyAt(l.storeID, .operations)) } label: {
                    MBRow(title: l.storeName, subtitle: "Keeps its own, locked by the rule: \(l.reason ?? "")", chevron: true) {
                        MBIconView(.lock, size: 16, color: MB.caution)
                    }
                }
                .buttonStyle(MBRowButtonStyle())
            }
            if kept.count > 8 { Text("and \(kept.count - 8) more").mbText(.caption, color: MB.inkFaint) }
            HStack(spacing: MB.Space.m) {
                if !kept.isEmpty || rule.plan.changing > 0 {
                    Button("Try the stores that differ again") {
                        let r = store.act { $0.setChainSupplier(chainID: summary.id, input: rule.input, to: rule.change) }
                        report(r, rule.providerName)
                    }
                    .buttonStyle(MBQuietButtonStyle())
                }
                Button("Each store decides") {
                    pending = PendingAction(title: "Release the \(rule.title.lowercased()) rule?", message: "The chain no longer fixes this input. Every store keeps the provider it has now and may change it on its own.", button: "Release") {
                        if store.settle(store.act { $0.releaseChainSupplier(chainID: summary.id, input: rule.input) }, "Each store now decides its own \(rule.title.lowercased()).", same: "Each store already decides its own \(rule.title.lowercased()).") { onRuleChanged() }
                    }
                }
                .buttonStyle(MBQuietButtonStyle())
                Spacer(minLength: 0)
            }
        }
    }

    private func confirmRule(_ r: ChainSupplyRowsSummary.Row, _ c: ChainSupplierChoice) {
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
        onRuleChanged()
        if plan.exceptions > 0 {
            MBHaptics.play(.refuse)
            store.show("\(name) is the rule. \(plan.changing) switched, \(plan.exceptions) keep their own (see the list).", tone: "warn")
        } else {
            MBHaptics.play(.stamp)
            store.show("\(name) is the rule for all the stores it governs.", tone: "good")
        }
    }
}
