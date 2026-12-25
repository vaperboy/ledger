import SwiftUI
import GameCore
import Businesses
import Simulation
import Countries

struct StructureSummary: ScreenSummary {
    struct Node: Equatable, Sendable, Identifiable {
        var id: String
        var parentID: String
        var kind: OwnershipNode.Kind
        var name: String
        var percent: Double
        var hold: OwnershipHold
        var crest: MBArtKey?
        var mark: EmblemSpec?
        var entityID: String?
        var shareText: String
        var needs: Bool
        var spoken: String
    }

    var nodes: [Node]
    var control: Double
    var influence: Double
    var passive: Double
    var line: String

    var links: [OwnershipLayout.Link] {
        nodes.map { (n: Node) -> OwnershipLayout.Link in OwnershipLayout.Link(id: n.id, parentID: n.parentID) }
    }

    @MainActor static func make(_ e: GameEngine, list: [GroupEntity]) -> StructureSummary {
        let tree: [StructureNode] = e.structureTree()
        var byCompany: [Int: StructureNode] = [:]
        for n in tree {
            if let c = n.companyID { byCompany[c] = n }
        }
        let chart: [OwnershipNode] = e.ownershipChart().sorted { (a: OwnershipNode, b: OwnershipNode) -> Bool in
            a.percent != b.percent ? a.percent > b.percent : a.name < b.name
        }
        let parents: Set<String> = Set(chart.map { (n: OwnershipNode) -> String in n.parentID })
        var nodes: [Node] = []
        var c: Double = 0
        var i: Double = 0
        var q: Double = 0
        for n in chart {
            var crest: MBArtKey? = nil
            var mark: EmblemSpec? = nil
            var entityID: String? = nil
            var needs = false
            let shareText: String = Figures.percentPoints(n.percent, decimals: 0)
            var spoken: [String] = [n.name, "your share \(shareText)"]
            var weight: Double = max(0, n.value)
            switch n.kind {
            case .company(let id):
                crest = EmpireArt.company(id, in: e)
                if let co = e.state.company(id) { mark = e.businessMark(co) }
                entityID = GroupEntities.find(list, companyID: id)?.id
                if let s = byCompany[id] {
                    needs = s.health == .struggling || s.waitingDecisions > 0
                    spoken.insert(s.roleLabel, at: 1)
                    spoken.append(e.homeCurrency.compact(s.value))
                }
                if let week = e.businessResults(companyID: id)?.lastSevenDays.estimatedProfit {
                    spoken.append((week >= 0 ? "+" : "-") + e.homeCurrency.compact(abs(week)) + " in the last 7 days")
                }
                if needs { spoken.append("needs you") }
            case .venture:
                if parents.contains(n.id) { weight = 0 }
                spoken.append(e.homeCurrency.compact(n.value))
            case .stake:
                spoken.append(e.homeCurrency.compact(n.value))
            }
            switch n.hold {
            case .control: c += weight
            case .influence: i += weight
            case .passive: q += weight
            }
            nodes.append(Node(id: n.id, parentID: n.parentID, kind: n.kind, name: n.name, percent: n.percent, hold: n.hold,
                              crest: crest, mark: mark, entityID: entityID, shareText: shareText, needs: needs,
                              spoken: spoken.joined(separator: ", ")))
        }
        let running: [Company] = e.state.companies.filter { (co: Company) -> Bool in co.status.isLive && co.status != .setup }
        let managers: Int = running.filter { (co: Company) -> Bool in co.managerID != nil }.count
        let byYou: Int = running.count - managers
        let waiting: Int = e.pendingDecisionCount
        let line: String = "\(managers) \(managers == 1 ? "manager" : "managers") \u{00B7} you run \(byYou) yourself \u{00B7} \(waiting) \(waiting == 1 ? "decision" : "decisions") waiting"
        let total: Double = c + i + q
        return StructureSummary(nodes: nodes, control: total > 0 ? c / total : 0, influence: total > 0 ? i / total : 0,
                                passive: total > 0 ? q / total : 0, line: line)
    }
}

enum OwnershipLayout {
    struct Link: Equatable, Sendable {
        var id: String
        var parentID: String
    }

    struct Placed: Equatable, Sendable {
        var points: [String: CGPoint]
        var size: CGSize
        var cell: CGFloat
    }

    static func place(_ links: [Link], width: CGFloat, cellMin: CGFloat, cellMax: CGFloat, nodeHeight: CGFloat, gap: CGFloat) -> Placed {
        let root: String = OwnershipNode.youID
        let known: Set<String> = Set(links.map { (l: Link) -> String in l.id })
        var children: [String: [String]] = [:]
        for l in links {
            let parent: String = known.contains(l.parentID) ? l.parentID : root
            children[parent, default: []].append(l.id)
        }
        var slots: [String: CGFloat] = [:]
        var depths: [String: Int] = [:]
        var leaves: CGFloat = 0
        var deepest: Int = 0
        func walk(_ id: String, _ depth: Int) {
            guard depths[id] == nil else { return }
            depths[id] = depth
            deepest = max(deepest, depth)
            let kids: [String] = children[id] ?? []
            for k in kids { walk(k, depth + 1) }
            if let first = kids.first.flatMap({ (k: String) -> CGFloat? in slots[k] }),
               let last = kids.last.flatMap({ (k: String) -> CGFloat? in slots[k] }) {
                slots[id] = (first + last) / 2
            } else {
                slots[id] = leaves + 0.5
                leaves += 1
            }
        }
        walk(root, 0)
        let columns: CGFloat = max(1, leaves)
        let cell: CGFloat = max(cellMin, min(cellMax, width / columns))
        let full: CGFloat = max(width, columns * cell)
        let inset: CGFloat = (full - columns * cell) / 2
        var points: [String: CGPoint] = [:]
        for (id, slot) in slots {
            points[id] = CGPoint(x: inset + slot * cell, y: CGFloat(depths[id] ?? 0) * (nodeHeight + gap))
        }
        let height: CGFloat = CGFloat(deepest) * (nodeHeight + gap) + nodeHeight
        return Placed(points: points, size: CGSize(width: full, height: height), cell: cell)
    }

    static func fit(content: CGFloat, width: CGFloat) -> CGFloat {
        content > width && content > 0 ? max(0.4, width / content) : 1
    }
}

extension OwnershipHold {
    var title: String {
        switch self {
        case .control: return "You decide"
        case .influence: return "You have a say"
        case .passive: return "You only earn"
        }
    }

    var rule: String {
        switch self {
        case .control: return "More than half"
        case .influence: return "20 to 50%"
        case .passive: return "Under 20%"
        }
    }

    var ink: MBPageInk {
        switch self {
        case .control: return MBPageInk(MB.brassHi)
        case .influence: return MBPageInk(MB.info)
        case .passive: return MBPageInk(MB.inkSoft)
        }
    }

    var lineWidth: CGFloat {
        switch self {
        case .control: return 7
        case .influence: return 4
        case .passive: return 2
        }
    }
}

struct GroupStructureTab: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var onAdd: () -> Void
    var onPick: (GroupEntity, GroupSection) -> Void
    @State private var width: CGFloat = 0
    @State private var zoom: CGFloat = 1
    @GestureState private var pinch: CGFloat = 1
    @ScaledMetric(relativeTo: .caption) private var cellMin: CGFloat = 96
    @ScaledMetric(relativeTo: .caption) private var textHeight: CGFloat = 56

    private let logo: CGFloat = 64
    private let gap: CGFloat = 52
    private var nodeHeight: CGFloat { logo + textHeight }

    var body: some View {
        let list: [GroupEntity] = GroupEntities.cached(store) ?? GroupEntities.build(engine)
        let sum: StructureSummary? = store.summary("structure") { (e: GameEngine) -> StructureSummary in StructureSummary.make(e, list: list) }
        if let sum {
            if sum.nodes.isEmpty {
                MBEmptyState(drawing: .emptyGroup, title: "One company so far. Found or buy another and it joins your group here.",
                             actionTitle: "Add to group", action: onAdd)
                    .mbCard()
                    .accessibilityIdentifier("empty-group")
            } else {
                VStack(spacing: MB.Space.l) {
                    Text(engine.groupName).mbText(.body, color: MB.inkSoft).multilineTextAlignment(.center)
                    tree(sum, list)
                    legend
                    hero(sum)
                }
                .frame(maxWidth: .infinity)
                .onGeometryChange(for: CGFloat.self) { (g: GeometryProxy) -> CGFloat in g.size.width } action: { (w: CGFloat) in width = w }
            }
        }
    }

    @ViewBuilder private func tree(_ sum: StructureSummary, _ list: [GroupEntity]) -> some View {
        if width > 0 {
            let placed: OwnershipLayout.Placed = OwnershipLayout.place(sum.links, width: width, cellMin: cellMin, cellMax: cellMin + 32,
                                                                       nodeHeight: nodeHeight, gap: gap)
            let fit: CGFloat = OwnershipLayout.fit(content: placed.size.width, width: width)
            let scale: CGFloat = min(1, max(fit, zoom * pinch))
            ScrollView(.horizontal) {
                chart(sum, placed, list)
                    .frame(width: placed.size.width, height: placed.size.height)
                    .scaleEffect(scale, anchor: .topLeading)
                    .frame(width: placed.size.width * scale, height: placed.size.height * scale, alignment: .topLeading)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            .defaultScrollAnchor(.center)
            .simultaneousGesture(
                MagnifyGesture()
                    .updating($pinch) { (v: MagnifyGesture.Value, state: inout CGFloat, _: inout Transaction) in state = v.magnification }
                    .onEnded { (v: MagnifyGesture.Value) in zoom = min(1, max(fit, zoom * v.magnification)) },
                isEnabled: fit < 1
            )
            if fit < 1 {
                Button(zoom > fit ? "Show all" : "Full size") {
                    MBHaptics.play(.select)
                    withAnimation(MBMotion.enter) { zoom = zoom > fit ? fit : 1 }
                }
                .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                .accessibilityIdentifier("structure-zoom")
            }
        }
    }

    private func chart(_ sum: StructureSummary, _ placed: OwnershipLayout.Placed, _ list: [GroupEntity]) -> some View {
        let order: [OwnershipHold] = [.passive, .influence, .control]
        let first: String? = sum.nodes.first?.id
        return ZStack {
            ForEach(order, id: \.self) { (hold: OwnershipHold) in
                links(sum, placed, hold)
                    .stroke(hold.ink, style: StrokeStyle(lineWidth: hold.lineWidth, lineCap: .round))
            }
            .accessibilityHidden(true)
            if let p = placed.points[OwnershipNode.youID] {
                you
                    .frame(width: placed.cell, height: nodeHeight, alignment: .top)
                    .position(x: p.x, y: p.y + nodeHeight / 2)
            }
            ForEach(sum.nodes) { (n: StructureSummary.Node) in
                if let p = placed.points[n.id] {
                    node(n, list)
                        .frame(width: placed.cell, height: nodeHeight, alignment: .top)
                        .coachAnchor(.groupCard, enabled: n.id == first)
                        .position(x: p.x, y: p.y + nodeHeight / 2)
                }
            }
        }
    }

    private func links(_ sum: StructureSummary, _ placed: OwnershipLayout.Placed, _ hold: OwnershipHold) -> Path {
        var path = Path()
        for n in sum.nodes where n.hold == hold {
            guard let to = placed.points[n.id] else { continue }
            guard let from = placed.points[n.parentID] ?? placed.points[OwnershipNode.youID] else { continue }
            let start = CGPoint(x: from.x, y: from.y + nodeHeight)
            let middle: CGFloat = (start.y + to.y) / 2
            path.move(to: start)
            path.addCurve(to: CGPoint(x: to.x, y: to.y - MB.Space.xs), control1: CGPoint(x: start.x, y: middle), control2: CGPoint(x: to.x, y: middle))
        }
        return path
    }

    private var you: some View {
        let name: String = engine.state.player.name
        return VStack(spacing: MB.Space.xs) {
            PlayerFace(identity: PlayerIdentity(id: name, name: name, isYou: true), size: logo)
            Text("You").mbText(.name, color: MB.ink)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("You")
    }

    private func node(_ n: StructureSummary.Node, _ list: [GroupEntity]) -> some View {
        let target: GroupEntity? = n.entityID.flatMap { (id: String) -> GroupEntity? in list.first(where: { (g: GroupEntity) -> Bool in g.id == id }) }
        return Button {
            MBHaptics.play(.tick)
            perform(n, target: target)
        } label: {
            VStack(spacing: MB.Space.xs) {
                CompanyCrest(art: n.crest, mark: n.mark, size: .s78, label: n.name)
                    .overlay(alignment: .topTrailing) {
                        if n.needs { Circle().fill(MB.caution).frame(width: 12, height: 12) }
                    }
                    .frame(width: logo, height: logo)
                Text(n.name)
                    .mbText(.name, color: MB.ink)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                    .multilineTextAlignment(.center)
                Text(n.shareText).mbText(.rowFigure, color: n.hold.ink.color).lineLimit(1)
            }
            .padding(.horizontal, MB.Space.xxs)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityLabel(n.spoken)
        .accessibilityIdentifier(target.map { (g: GroupEntity) -> String in "group-entity-\(g.id)" } ?? "group-node-\(n.id)")
    }

    private func perform(_ n: StructureSummary.Node, target: GroupEntity?) {
        switch n.kind {
        case .company(let id):
            if let target { onPick(target, .overview) } else { store.openCompany(id) }
        case .venture: store.openVentures()
        case .stake: store.openMarket(tab: .overview)
        }
    }

    private var legend: some View {
        VStack(spacing: 0) {
            ForEach(OwnershipHold.allCases, id: \.self) { (hold: OwnershipHold) in
                HStack(spacing: MB.Space.l) {
                    Capsule().fill(hold.ink).frame(width: 24, height: hold.lineWidth)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(hold.title).mbText(.name, color: MB.ink)
                        Text(hold.rule).mbText(.caption, color: MB.inkSoft)
                    }
                    Spacer(minLength: 0)
                }
                .frame(minHeight: MB.Space.row)
                .overlay(alignment: .top) { Rectangle().fill(MBPageInk(MB.hair)).frame(height: 1) }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func hero(_ sum: StructureSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            Text("Control").mbText(.cardTitle, color: MB.inkBright)
            if sum.control + sum.influence + sum.passive > 0 {
                OwnershipBar(segments: [
                    OwnershipBar.Segment(id: "control", label: "Control", percent: sum.control * 100, isYou: false, color: MB.brassHi),
                    OwnershipBar.Segment(id: "influence", label: "Influence", percent: sum.influence * 100, isYou: false, color: MB.info),
                    OwnershipBar.Segment(id: "passive", label: "Passive", percent: sum.passive * 100, isYou: false, color: MB.inkFaint),
                ])
            }
            Text(sum.line).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("structure-summary")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }
}
