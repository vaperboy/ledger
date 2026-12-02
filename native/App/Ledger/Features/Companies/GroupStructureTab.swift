import SwiftUI
import GameCore
import Businesses
import Simulation

struct StructureSummary: ScreenSummary {
    struct Item: Equatable, Sendable, Identifiable {
        var node: StructureNode
        var crest: MBArtKey
        var valueText: String
        var weekChange: Double?
        var entityID: String?
        var own: Bool
        var id: String { node.id }
    }

    var items: [String: Item]
    var children: [String: [String]]
    var hasKids: Set<String>
    var autoExpanded: Set<String>
    var control: Double
    var influence: Double
    var passive: Double
    var line: String
    var count: Int
    var totalText: String
    var totalChange: Double?
    var changeTexts: [String: String]

    @MainActor static func make(_ e: GameEngine, list: [GroupEntity]) -> StructureSummary {
        let nodes: [StructureNode] = e.structureTree()
        let mgmt: GroupManagement = e.groupManagement()
        var items: [String: Item] = [:]
        var kids: [String: [String]] = [:]
        var parents = Set<String>()
        var byID: [String: StructureNode] = [:]
        for n in nodes {
            byID[n.id] = n
            if let p = n.parentID {
                kids[p, default: []].append(n.id)
                parents.insert(p)
            }
        }
        let hist: DayHistory = e.dayHistory
        func weekChange(_ ids: [Int]) -> Double? {
            var amount: Double = 0
            var any = false
            for i in ids {
                guard let c = DayHistory.change(hist.perCompany[i] ?? [], days: 7) else { continue }
                any = true
                amount += c.amount
            }
            return any ? amount : nil
        }
        var changeTexts: [String: String] = [:]
        for n in nodes {
            let own: Bool = n.kind == .chain || n.kind == .company
            var target: GroupEntity? = nil
            if n.kind == .chain, let cid = Int(n.id.dropFirst("chain:".count)) {
                target = list.first(where: { (g: GroupEntity) -> Bool in g.chainID == cid })
            } else if let c = n.companyID {
                target = GroupEntities.find(list, companyID: c)
            }
            let companyID: Int? = target?.companyID ?? n.companyID
            let crest: MBArtKey = companyID.map { (id: Int) -> MBArtKey in EmpireArt.company(id, in: e) } ?? EmpireArt.trade("")
            var week: Double? = nil
            if n.kind == .chain { week = weekChange(target?.members ?? []) } else if let c = n.companyID { week = weekChange([c]) }
            if let week { changeTexts[n.id] = (week >= 0 ? "+" : "-") + e.homeCurrency.short(abs(week)).tidyMoney + " this week" }
            items[n.id] = Item(node: n, crest: crest, valueText: e.homeCurrency.short(n.value).tidyMoney, weekChange: week, entityID: own ? target?.id : nil, own: own)
        }
        var auto = Set<String>()
        for n in nodes where n.health == .struggling || n.waitingDecisions > 0 {
            var p: String? = n.parentID
            while let id = p, id != "you" {
                auto.insert(id)
                p = byID[id]?.parentID
            }
        }
        var c: Double = 0
        var i: Double = 0
        var q: Double = 0
        for n in nodes where n.kind != .you && n.kind != .chain {
            let w: Double = max(0, n.value)
            if n.ownerYouPercent > 50 { c += w } else if n.ownerYouPercent >= 20 { i += w } else { q += w }
        }
        let total: Double = c + i + q
        let managers: Int = mgmt.managerCount
        let byYou: Int = mgmt.runByYou.count
        let waiting: Int = e.boardDecisionsWaiting
        let line: String = "\(managers) \(managers == 1 ? "manager" : "managers") \u{00B7} you run \(byYou) yourself \u{00B7} \(waiting) \(waiting == 1 ? "decision" : "decisions") waiting"
        return StructureSummary(items: items, children: kids, hasKids: parents, autoExpanded: auto,
                                control: total > 0 ? c / total : 0, influence: total > 0 ? i / total : 0, passive: total > 0 ? q / total : 0,
                                line: line, count: nodes.count, totalText: e.homeCurrency.short(e.netWorth.companies).tidyMoney,
                                totalChange: DayHistory.change(hist.companies, days: 7)?.amount, changeTexts: changeTexts)
    }
}

struct GroupStructureTab: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var onAdd: () -> Void
    var onPick: (GroupEntity, GroupSection) -> Void
    @State private var expanded: Set<String> = []
    @State private var seeded = false

    private struct Row: Identifiable {
        var item: StructureSummary.Item
        var depth: Int
        var index: Int
        var id: String { item.id }
    }

    var body: some View {
        let list: [GroupEntity] = GroupEntities.cached(store) ?? GroupEntities.build(engine)
        let sum: StructureSummary? = store.summary("structure") { (e: GameEngine) -> StructureSummary in StructureSummary.make(e, list: list) }
        if let sum {
            let rows: [Row] = rows(sum)
            let firstID: String? = rows.first?.id
            Group {
                if sum.count > 1 {
                    VStack(alignment: .leading, spacing: MB.Space.s) {
                        header(sum)
                        VStack(spacing: MB.Space.xs) {
                            ForEach(rows) { (r: Row) in
                                row(r, sum, list)
                                    .coachAnchor(.groupCard, enabled: r.id == firstID)
                                    .transition(r.depth > 0 ? .opacity.animation(MBMotion.enter) : .identity)
                            }
                        }
                        hero(sum)
                    }
                } else {
                    MBEmptyState(drawing: .emptyGroup, title: "One company so far. Found or buy another and it joins your group here.",
                                 actionTitle: "Add to group", action: onAdd)
                        .mbCard()
                        .accessibilityIdentifier("empty-group")
                }
            }
            .onAppear { seed(sum) }
        }
    }

    private func rows(_ sum: StructureSummary) -> [Row] {
        var out: [Row] = []
        func walk(_ id: String, _ depth: Int) {
            for (n, cid) in (sum.children[id] ?? []).enumerated() {
                guard let item = sum.items[cid] else { continue }
                out.append(Row(item: item, depth: depth, index: n))
                if expanded.contains(cid) { walk(cid, depth + 1) }
            }
        }
        walk("you", 0)
        return out
    }

    private func seed(_ sum: StructureSummary) {
        guard !seeded, sum.count > 1 else { return }
        seeded = true
        expanded.formUnion(sum.autoExpanded)
    }

    private func toggle(_ id: String) {
        MBHaptics.play(.select)
        withAnimation(expanded.contains(id) ? MBMotion.exit : MBMotion.enter) {
            if expanded.contains(id) { expanded.remove(id) } else { expanded.insert(id) }
        }
    }

    private func pill(_ h: StructureNode.Health) -> (String, MBStatusPill.State) {
        switch h {
        case .thriving, .healthy: return ("Healthy", .ok)
        case .tight: return ("Tight", .tight)
        case .struggling: return ("Losing", .bad)
        case .setup: return ("Setting up", .live)
        }
    }

    private func row(_ r: Row, _ sum: StructureSummary, _ list: [GroupEntity]) -> some View {
        let item: StructureSummary.Item = r.item
        let n: StructureNode = item.node
        let open: Bool = expanded.contains(n.id)
        let p: (String, MBStatusPill.State) = pill(n.health)
        let target: GroupEntity? = item.entityID.flatMap { (id: String) -> GroupEntity? in list.first(where: { (g: GroupEntity) -> Bool in g.id == id }) }
        return HStack(spacing: 0) {
            Button { MBHaptics.play(.tick); perform(n, own: item.own, target: target) } label: {
                MBRow(title: n.name, subtitle: n.roleLabel,
                      leading: { MBCrestWell(art: item.crest, size: .s44, label: n.name) },
                      trailing: {
                          VStack(alignment: .trailing, spacing: MB.Space.xs) {
                              Text(item.valueText).mbText(.rowFigure, color: MB.inkBright)
                              if let w = item.weekChange, let t = sum.changeTexts[n.id] {
                                  Text(t).mbText(.caption, color: w >= 0 ? MB.gain : MB.loss)
                              }
                              MBStatusPill(text: p.0, state: p.1)
                          }
                      })
            }
            .buttonStyle(MBRowButtonStyle())
            .accessibilityIdentifier(target.map { (g: GroupEntity) -> String in "group-entity-\(g.id)" } ?? "group-node-\(n.id)")
            if sum.hasKids.contains(n.id) {
                Button { toggle(n.id) } label: {
                    MBIconView(.chevron, size: 14, color: MB.inkFaint)
                        .rotationEffect(.degrees(open ? 90 : 0))
                        .animation(MBMotion.enter, value: open)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(MBPressStyle())
                .accessibilityLabel(open ? "Collapse" : "Expand")
                .accessibilityIdentifier("group-expand-\(n.id)")
            }
        }
        .padding(.leading, CGFloat(r.depth) * 16)
        .overlay { if r.depth > 0 { connector(depth: r.depth) } }
        .modifier(StaggerIf(index: r.depth > 0 ? r.index : nil))
        .modifier(GrowSourceIf(route: target.map { (g: GroupEntity) -> NavRoute in .entity(g.id, .overview) }))
    }

    private func connector(depth: Int) -> some View {
        GeometryReader { (g: GeometryProxy) in
            let x: CGFloat = 8 + CGFloat(depth - 1) * 16
            Path { (p: inout Path) in
                p.move(to: CGPoint(x: x, y: -MB.Space.xs))
                p.addLine(to: CGPoint(x: x, y: g.size.height / 2))
                p.addLine(to: CGPoint(x: x + 6, y: g.size.height / 2))
            }
            .stroke(MB.hair, lineWidth: 1)
        }
        .allowsHitTesting(false)
    }

    private func perform(_ n: StructureNode, own: Bool, target: GroupEntity?) {
        switch n.primaryAction {
        case .decide: go(target, .board, n)
        case .appointManager: go(target, .overview, n)
        case .fix, .open: go(own ? target : nil, .overview, n)
        }
    }

    private func go(_ g: GroupEntity?, _ section: GroupSection, _ n: StructureNode) {
        if let g { onPick(g, section) } else if let c = n.companyID { store.openCompany(c) }
    }

    private func header(_ sum: StructureSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text("Group value").mbText(.caption, color: MB.inkSoft)
            Text(sum.totalText).mbText(.cardFigure, color: MB.inkBright)
            if let w = sum.totalChange {
                Text((w >= 0 ? "+" : "-") + engine.homeCurrency.short(abs(w)).tidyMoney + " this week")
                    .mbText(.caption, color: w >= 0 ? MB.gain : MB.loss)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, MB.Space.xs)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("group-value")
    }

    private func hero(_ sum: StructureSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            Text("Control").mbText(.cardTitle, color: MB.inkBright)
            if sum.control + sum.influence + sum.passive > 0 {
                OwnershipBar(segments: [
                    OwnershipBar.Segment(id: "control", label: "Control", percent: sum.control * 100, isYou: false, color: MB.brassHi),
                    OwnershipBar.Segment(id: "influence", label: "Influence", percent: sum.influence * 100, isYou: false, color: MB.brass.opacity(0.6)),
                    OwnershipBar.Segment(id: "passive", label: "Passive", percent: sum.passive * 100, isYou: false, color: MB.inkFaint),
                ])
            }
            Text(sum.line).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("structure-summary")
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

}

private struct GrowSourceIf: ViewModifier {
    var route: NavRoute?

    @ViewBuilder func body(content: Content) -> some View {
        if let route { content.mbGrowSource(route) } else { content }
    }
}

private struct StaggerIf: ViewModifier {
    var index: Int?

    @ViewBuilder func body(content: Content) -> some View {
        if let index { content.mbStagger(index) } else { content }
    }
}
