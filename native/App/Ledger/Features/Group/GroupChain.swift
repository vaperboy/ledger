import SwiftUI
import GameCore
import Businesses
import Simulation

struct ChainDrawing: Equatable {
    struct Box: Equatable, Identifiable {
        var id: String
        var title: String
        var detail: String
        var tradeID: String
        var gap: Bool
    }

    struct Edge: Equatable, Identifiable {
        var id: String
        var from: String
        var to: String
        var label: String
        var state: ChainState
    }

    var top: [Box]
    var middle: [Box]
    var bottom: Box
    var edges: [Edge]

    static func listed(_ words: [String]) -> String {
        let lower: [String] = words.map { (w: String) -> String in w.lowercased() }
        guard lower.count > 1 else { return lower.first ?? "" }
        return lower.dropLast().joined(separator: ", ") + " and " + (lower.last ?? "")
    }

    static func make(_ chain: GroupChainRead, end: ChainNodeRead) -> ChainDrawing {
        var top: [String: Box] = [:]
        var middle: [String: Box] = [:]
        var labels: [String: (from: String, to: String, words: [String], state: ChainState)] = [:]
        func edge(_ from: String, _ to: String, _ word: String, _ state: ChainState) {
            let key: String = from + ">" + to
            var held = labels[key] ?? (from, to, [], state)
            if !held.words.contains(word) { held.words.append(word) }
            labels[key] = held
        }
        func company(_ node: ChainNodeRead) -> Box {
            Box(id: "co-\(node.id)", title: node.name, detail: listed(node.makes), tradeID: node.tradeID, gap: false)
        }
        func gapBox(_ need: ChainNeedRead) -> Box {
            Box(id: "gap-" + need.id, title: need.name + " maker", detail: "you have none", tradeID: "", gap: true)
        }
        let linked: [ChainNeedRead] = end.needs.filter { (n: ChainNeedRead) -> Bool in n.state == .flows || n.state == .off }
        for need in linked {
            guard let first = need.makerIDs.first, let maker = chain.node(first) else { continue }
            if maker.tradeID == "farm" {
                top["co-\(maker.id)"] = company(maker)
            } else {
                middle["co-\(maker.id)"] = company(maker)
                for input in maker.needs where input.state != .outside {
                    if let from = input.makerIDs.first, let farm = chain.node(from), farm.tradeID == "farm" {
                        top["co-\(farm.id)"] = company(farm)
                        edge("co-\(farm.id)", "co-\(maker.id)", input.name.lowercased(), input.state)
                    }
                }
            }
            edge("co-\(maker.id)", "co-\(end.id)", need.name.lowercased(), need.state)
        }
        if let worst = biggestGap(end) {
            middle["gap-" + worst.id] = gapBox(worst)
            edge("gap-" + worst.id, "co-\(end.id)", worst.name.lowercased(), .gap)
        }
        return ChainDrawing(top: top.values.sorted { (a: Box, b: Box) -> Bool in a.id < b.id },
                            middle: Array(middle.values.sorted { (a: Box, b: Box) -> Bool in a.id < b.id }.prefix(3)),
                            bottom: Box(id: "co-\(end.id)", title: end.name, detail: "your company", tradeID: end.tradeID, gap: false),
                            edges: labels.keys.sorted().compactMap { (key: String) -> Edge? in
                                labels[key].map { held in Edge(id: key, from: held.from, to: held.to, label: listed(held.words), state: held.state) }
                            })
    }

    static func biggestGap(_ node: ChainNodeRead) -> ChainNeedRead? {
        node.needs.filter { (n: ChainNeedRead) -> Bool in n.state == .gap }
            .max { (a: ChainNeedRead, b: ChainNeedRead) -> Bool in (a.monthlyOutside, b.id) < (b.monthlyOutside, a.id) }
    }
}

private struct ChainBoxBounds: PreferenceKey {
    static let defaultValue: [String: Anchor<CGRect>] = [:]
    static func reduce(value: inout [String: Anchor<CGRect>], nextValue: () -> [String: Anchor<CGRect>]) {
        value.merge(nextValue()) { (a: Anchor<CGRect>, _: Anchor<CGRect>) -> Anchor<CGRect> in a }
    }
}

struct ChainPicture: View {
    let drawing: ChainDrawing
    let look: PlayerLook
    var onGap: (String) -> Void

    var body: some View {
        VStack(spacing: MB.Space.xxl) {
            row(drawing.top)
            row(drawing.middle)
            row([drawing.bottom])
        }
        .frame(maxWidth: .infinity)
        .overlayPreferenceValue(ChainBoxBounds.self) { (bounds: [String: Anchor<CGRect>]) in
            GeometryReader { (geo: GeometryProxy) in
                ForEach(drawing.edges) { (e: ChainDrawing.Edge) in
                    if let a = bounds[e.from], let b = bounds[e.to] { link(e, from: geo[a], to: geo[b]) }
                }
            }
            .allowsHitTesting(false)
        }
    }

    @ViewBuilder private func row(_ boxes: [ChainDrawing.Box]) -> some View {
        if !boxes.isEmpty {
            HStack(alignment: .top, spacing: MB.Space.m) {
                ForEach(boxes) { (b: ChainDrawing.Box) in box(b) }
            }
        }
    }

    private func box(_ b: ChainDrawing.Box) -> some View {
        Button {
            guard b.gap else { return }
            MBHaptics.play(.tick)
            onGap(String(b.id.dropFirst(4)))
        } label: {
            VStack(spacing: MB.Space.xxs) {
                if b.gap {
                    Text("?").mbText(.cardFigure, color: look.loss).frame(height: 48)
                } else {
                    MBArt(EmpireArt.trade(b.tradeID), contentMode: .fit).frame(height: 48)
                }
                Text(b.title).mbText(.caption, color: look.ink).multilineTextAlignment(.center)
                Text(b.detail).mbText(.micro, color: b.gap ? look.loss : look.soft).multilineTextAlignment(.center)
            }
            .padding(MB.Space.s)
            .frame(maxWidth: 190)
            .background(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous).fill(look.tile))
            .overlay {
                if b.gap {
                    RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous).strokeBorder(look.loss, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .disabled(!b.gap)
        .anchorPreference(key: ChainBoxBounds.self, value: .bounds) { (a: Anchor<CGRect>) -> [String: Anchor<CGRect>] in [b.id: a] }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("chain-box-" + b.id)
    }

    private func link(_ e: ChainDrawing.Edge, from: CGRect, to: CGRect) -> some View {
        let start = CGPoint(x: from.midX, y: from.maxY)
        let end = CGPoint(x: to.midX, y: to.minY)
        let color: Color = e.state == .gap ? look.loss : (e.state == .flows ? look.gain : look.soft)
        let middle = CGPoint(x: (start.x + end.x) / 2, y: (start.y + end.y) / 2)
        return ZStack {
            Path { (p: inout Path) in
                p.move(to: start)
                p.addCurve(to: end, control1: CGPoint(x: start.x, y: middle.y), control2: CGPoint(x: end.x, y: middle.y))
            }
            .stroke(color, style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: e.state == .flows ? [] : [4, 5]))
            Text(e.label)
                .mbText(.micro, color: color)
                .padding(.horizontal, MB.Space.s)
                .padding(.vertical, MB.Space.xxs)
                .background(Capsule().fill(look.solid))
                .position(middle)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(e.label + (e.state == .gap ? ", bought outside" : (e.state == .flows ? ", from your own company" : ", link off")))
    }
}

struct GroupChainPage: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    @State private var picked: Int?
    @State private var gap: ChainGapTarget?

    var body: some View {
        let chain: GroupChainRead? = store.memo("groupChain") { (e: GameEngine) -> GroupChainRead in e.groupChain() }
        let look: PlayerLook = PlayerLook.current(store)
        LookPage(title: "Chain", detail: engine.groupName) {
            VStack(alignment: .leading, spacing: MB.Space.l) {
                if let chain, let end = chain.ends.first(where: { (n: ChainNodeRead) -> Bool in n.id == picked }) ?? chain.ends.first {
                    headline(chain, look)
                    if chain.ends.count > 1 { chooser(chain.ends, end, look) }
                    ChainPicture(drawing: ChainDrawing.make(chain, end: end), look: look) { (good: String) in
                        gap = ChainGapTarget(companyID: end.id, good: good)
                    }
                    gaps(end, look)
                    links(chain, end, look)
                } else {
                    Text("None of your companies buys goods yet.").mbText(.body, color: look.soft)
                        .accessibilityIdentifier("chain-empty")
                }
            }
        }
        .navigationDestination(item: $gap) { (t: ChainGapTarget) in
            GroupChainGapPage(companyID: t.companyID, good: GoodID(rawValue: t.good))
        }
    }

    private func headline(_ chain: GroupChainRead, _ look: PlayerLook) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Money going to outside suppliers each month").mbText(.body, color: look.soft)
            Text(store.amount(chain.monthlyOutside)).mbText(.pageFigure, color: look.ink).lineLimit(1).minimumScaleFactor(0.5)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("chain-outside")
    }

    private func chooser(_ ends: [ChainNodeRead], _ now: ChainNodeRead, _ look: PlayerLook) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: MB.Space.s) {
                ForEach(ends) { (n: ChainNodeRead) in
                    Button {
                        MBHaptics.play(.tick)
                        picked = n.id
                    } label: {
                        Text(n.name)
                            .mbText(.caption, color: n.id == now.id ? look.buttonInk : look.ink)
                            .padding(.horizontal, MB.Space.m)
                            .frame(minHeight: MB.Space.touch)
                            .background(Capsule().fill(n.id == now.id ? look.button : look.tile))
                    }
                    .buttonStyle(MBPressStyle())
                    .accessibilityAddTraits(n.id == now.id ? [.isSelected] : [])
                    .accessibilityIdentifier("chain-end-\(n.id)")
                }
            }
        }
        .scrollIndicators(.hidden)
    }

    private func gaps(_ end: ChainNodeRead, _ look: PlayerLook) -> some View {
        let missing: [ChainNeedRead] = end.needs.filter { (n: ChainNeedRead) -> Bool in n.state == .gap }
            .sorted { (a: ChainNeedRead, b: ChainNeedRead) -> Bool in a.monthlyOutside > b.monthlyOutside }
        let other: [ChainNeedRead] = end.needs.filter { (n: ChainNeedRead) -> Bool in n.state == .outside && n.monthlyOutside >= 1 }
        return VStack(spacing: 0) {
            ForEach(missing) { (n: ChainNeedRead) in
                Button {
                    MBHaptics.play(.tick)
                    gap = ChainGapTarget(companyID: end.id, good: n.id)
                } label: {
                    line(dot: look.loss, title: n.name + " gap", detail: saving(end.id, n), figure: store.amount(n.monthlyOutside), note: "paid outside", look: look)
                }
                .buttonStyle(MBPressStyle())
                .accessibilityIdentifier("chain-gap-" + n.id)
            }
            if !other.isEmpty {
                line(dot: look.soft, title: "Other outside buys", detail: ChainDrawing.listed(other.map { (n: ChainNeedRead) -> String in n.name }),
                     figure: store.amount(other.reduce(0) { (a: Double, n: ChainNeedRead) -> Double in a + n.monthlyOutside }), look: look)
                    .accessibilityIdentifier("chain-other")
            }
            if let worst = ChainDrawing.biggestGap(end) {
                Button {
                    MBHaptics.play(.tick)
                    gap = ChainGapTarget(companyID: end.id, good: worst.id)
                } label: {
                    Text("Close the \(worst.name.lowercased()) gap").frame(maxWidth: .infinity)
                }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .padding(.top, MB.Space.l)
                .accessibilityIdentifier("chain-close-gap")
            }
        }
    }

    private func saving(_ companyID: Int, _ need: ChainNeedRead) -> String {
        let read: ChainGapRead? = store.memo("groupChainGap.\(companyID).\(need.id)") { (e: GameEngine) -> ChainGapRead? in e.chainGap(companyID: companyID, good: need.good) } ?? nil
        guard let save = read?.monthlySaving, save >= 1 else { return "Bought outside" }
        return "Close it and save \(store.amount(save)) a month"
    }

    private func line(dot: Color, title: String, detail: String, figure: String, note: String = "", look: PlayerLook) -> some View {
        HStack(spacing: MB.Space.m) {
            Circle().fill(dot).frame(width: 9, height: 9)
            VStack(alignment: .leading, spacing: 0) {
                Text(title).mbText(.name, color: look.ink)
                Text(detail).mbText(.caption, color: look.soft).multilineTextAlignment(.leading)
            }
            Spacer(minLength: MB.Space.s)
            VStack(alignment: .trailing, spacing: 0) {
                Text(figure).mbText(.name, color: look.ink)
                if !note.isEmpty { Text(note).mbText(.caption, color: look.soft) }
            }
        }
        .padding(.vertical, MB.Space.s)
        .frame(maxWidth: .infinity, minHeight: MB.Space.touch)
        .contentShape(Rectangle())
        .overlay(alignment: .bottom) { Rectangle().fill(look.line).frame(height: 1) }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func links(_ chain: GroupChainRead, _ end: ChainNodeRead, _ look: PlayerLook) -> some View {
        let nodes: [ChainNodeRead] = [end] + chain.nodes.filter { (n: ChainNodeRead) -> Bool in
            end.needs.contains { (need: ChainNeedRead) -> Bool in need.makerIDs.first == n.id }
        }
        let rows: [ChainLinkLine] = nodes.flatMap { (n: ChainNodeRead) -> [ChainLinkLine] in
            n.needs.filter { (need: ChainNeedRead) -> Bool in need.state == .flows || need.state == .off }
                .map { (need: ChainNeedRead) -> ChainLinkLine in
                    ChainLinkLine(companyID: n.id, good: need.good, title: need.name + " to " + n.name,
                                  maker: need.makerIDs.first.flatMap { (id: Int) -> String? in chain.node(id)?.name } ?? "", on: need.state == .flows)
                }
        }
        if !rows.isEmpty {
            VStack(spacing: 0) {
                ForEach(rows) { (r: ChainLinkLine) in
                    HStack(spacing: MB.Space.m) {
                        VStack(alignment: .leading, spacing: 0) {
                            Text(r.title).mbText(.name, color: look.ink)
                            Text("From " + r.maker).mbText(.caption, color: look.soft)
                        }
                        Spacer(minLength: MB.Space.s)
                        MBSwitch(isOn: Binding(get: { r.on }, set: { (on: Bool) in
                            _ = store.act { (e: inout GameEngine) -> Void in e.setChainLink(companyID: r.companyID, good: r.good, on: on) }
                        }), label: r.title)
                    }
                    .frame(minHeight: MB.Space.row)
                    .overlay(alignment: .bottom) { Rectangle().fill(look.line).frame(height: 1) }
                    .accessibilityIdentifier("chain-link-\(r.companyID)-\(r.good.rawValue)")
                }
            }
        }
    }
}

struct PickMark: View {
    var on: Bool
    let look: PlayerLook

    var body: some View {
        ZStack {
            Circle().strokeBorder(on ? look.accent : look.soft, lineWidth: 1.5)
            if on {
                Circle().fill(look.accent)
                MBIconView(.check, size: MB.Icon.s, color: look.buttonInk)
            }
        }
        .frame(width: 26, height: 26)
    }
}

struct ChainLinkLine: Identifiable {
    var companyID: Int
    var good: GoodID
    var title: String
    var maker: String
    var on: Bool
    var id: String { "\(companyID)-\(good.rawValue)" }
}

struct ChainGapTarget: Identifiable, Hashable {
    var companyID: Int
    var good: String
    var id: String { "\(companyID)-\(good)" }
}

struct GroupChainGapPage: View {
    enum Way: String, CaseIterable { case make, buy, deal }

    @Environment(GameStore.self) var store
    @Environment(\.dismiss) private var dismiss
    var companyID: Int
    var good: GoodID
    @State private var way: Way = .make
    @State private var showDeals = false
    @State private var terms: ChainSupplyTerms?

    var body: some View {
        let look: PlayerLook = PlayerLook.current(store)
        let gap: ChainGapRead? = store.memo("groupChainGap.\(companyID).\(good.rawValue)") { (e: GameEngine) -> ChainGapRead? in e.chainGap(companyID: companyID, good: good) } ?? nil
        LookPage(title: "Close the gap", detail: store.engine?.groupName ?? "") {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                if let gap {
                    Text("\(gap.buyerName) buys \(gap.name.lowercased()) outside").mbText(.cardTitle, color: look.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(subtitle(gap)).mbText(.body, color: look.soft).fixedSize(horizontal: false, vertical: true)
                    card(.make, title: "Make it yourself", detail: makeDetail(gap), look: look, thumb: { siteArt(gap, look) }) { figures(gap, look) }
                    card(.buy, title: "Buy a maker from a player", detail: "Companies players are selling", look: look, thumb: { iconThumb(.storefront, look) }) { EmptyView() }
                    card(.deal, title: "Deal with a player", detail: dealDetail(gap), look: look, thumb: { dealThumb(gap, look) }) { dealFigures(gap, look) }
                    main(gap)
                } else {
                    Text("This gap is closed.").mbText(.body, color: look.soft).accessibilityIdentifier("chain-gap-closed")
                }
            }
        }
        .navigationDestination(isPresented: $showDeals) { SupplyDealsScreen() }
        .navigationDestination(item: $terms) { (t: ChainSupplyTerms) in ChainSupplyContractPage(terms: t) }
    }

    private func subtitle(_ gap: ChainGapRead) -> String {
        let money: String = store.amount(gap.monthlyOutside) + " a month."
        guard !gap.ownInputs.isEmpty else { return money }
        return money + " You already make the \(ChainDrawing.listed(gap.ownInputs))."
    }

    private func makeDetail(_ gap: ChainGapRead) -> String {
        let place: String = gap.needsFarm ? "farm" : "factory"
        guard let site = gap.sites.first else { return "You have no \(place) in this country yet" }
        return "Add a \(gap.name.lowercased()) line at \(site.companyName)"
    }

    @ViewBuilder private func figures(_ gap: ChainGapRead, _ look: PlayerLook) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: MB.Space.l) { facts(gap, look) }
            VStack(alignment: .leading, spacing: MB.Space.s) { facts(gap, look) }
        }
    }

    @ViewBuilder private func facts(_ gap: ChainGapRead, _ look: PlayerLook) -> some View {
        fact(store.amount(gap.cost), "once", look.ink, look)
        fact((gap.monthlySaving >= 0 ? "+" : "\u{2212}") + store.amount(abs(gap.monthlySaving)), "a month", look.money(gap.monthlySaving), look)
        if let months = gap.paybackMonths { fact("\(months) \(months == 1 ? "month" : "months")", "to pay back", look.ink, look) }
    }

    private func fact(_ figure: String, _ words: String, _ color: Color, _ look: PlayerLook) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(figure).mbText(.name, color: color).lineLimit(1).mbFixedUnlessLarge()
            Text(words).mbText(.caption, color: look.soft)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func dealDetail(_ gap: ChainGapRead) -> String {
        guard let deal = gap.deal else { return "A player sends it every week. You can stop any time." }
        return "\(deal.sellerName) sends \(deal.weeklyUnits) \(deal.unitName) every week"
    }

    @ViewBuilder private func dealFigures(_ gap: ChainGapRead, _ look: PlayerLook) -> some View {
        if let deal = gap.deal {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: MB.Space.l) { dealFacts(deal, look) }
                VStack(alignment: .leading, spacing: MB.Space.s) { dealFacts(deal, look) }
            }
        }
    }

    @ViewBuilder private func dealFacts(_ deal: ChainDealRead, _ look: PlayerLook) -> some View {
        fact(store.amount(0), "to start", look.ink, look)
        fact((deal.monthlySaving >= 0 ? "+" : "\u{2212}") + store.amount(abs(deal.monthlySaving)), "a month", look.money(deal.monthlySaving), look)
        fact("Any time", "you can stop", look.ink, look)
    }

    private func siteArt(_ gap: ChainGapRead, _ look: PlayerLook) -> some View {
        MBArt(EmpireArt.trade(gap.needsFarm ? "farm" : "factory"), contentMode: .fit)
            .padding(MB.Space.xs)
            .frame(width: 48, height: 48)
            .background(RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous).fill(look.line))
            .accessibilityHidden(true)
    }

    private func iconThumb(_ icon: MBIcon, _ look: PlayerLook) -> some View {
        MBIconView(icon, size: MB.Icon.l, color: look.accent)
            .frame(width: 48, height: 48)
            .background(Circle().fill(look.line))
    }

    @ViewBuilder private func dealThumb(_ gap: ChainGapRead, _ look: PlayerLook) -> some View {
        if let deal = gap.deal {
            MBPortrait(face: nil, name: deal.sellerName, mood: nil, size: .m, label: deal.sellerName, ring: .none)
        } else {
            iconThumb(.handshake, look)
        }
    }

    private func card<Thumb: View, Extra: View>(_ value: Way, title: String, detail: String, look: PlayerLook, @ViewBuilder thumb: () -> Thumb, @ViewBuilder extra: () -> Extra) -> some View {
        let on: Bool = way == value
        return Button {
            MBHaptics.play(.tick)
            way = value
        } label: {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                HStack(spacing: MB.Space.m) {
                    thumb()
                    VStack(alignment: .leading, spacing: 0) {
                        Text(title).mbText(.name, color: look.ink).multilineTextAlignment(.leading)
                        Text(detail).mbText(.caption, color: look.soft).multilineTextAlignment(.leading)
                    }
                    Spacer(minLength: MB.Space.s)
                    PickMark(on: on, look: look)
                }
                extra()
            }
            .padding(MB.Space.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous).fill(look.tile))
            .overlay(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous).strokeBorder(on ? look.accent : Color.clear, lineWidth: 1.5))
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityAddTraits(on ? [.isSelected] : [])
        .accessibilityIdentifier("chain-way-" + value.rawValue)
    }

    private func main(_ gap: ChainGapRead) -> some View {
        let title: String
        switch way {
        case .make: title = gap.sites.isEmpty ? "Start a \(gap.needsFarm ? "farm" : "factory")" : "Add the \(gap.name.lowercased()) line"
        case .buy: title = "See companies for sale"
        case .deal: title = gap.deal.map { (d: ChainDealRead) -> String in "Buy from \(d.sellerName)" } ?? "Open supply deals"
        }
        return Button {
            MBHaptics.play(.tick)
            take(gap)
        } label: {
            Text(title).frame(maxWidth: .infinity)
        }
        .buttonStyle(MBPrimaryButtonStyle(size: .large))
        .padding(.top, MB.Space.s)
        .accessibilityIdentifier("chain-gap-go")
    }

    private func take(_ gap: ChainGapRead) {
        switch way {
        case .buy: store.openApp(.marketplace)
        case .deal:
            guard let deal = gap.deal else { showDeals = true; return }
            terms = ChainSupplyTerms(companyID: companyID, good: good, buyerName: gap.buyerName, goodName: gap.name, deal: deal)
        case .make:
            guard let site = gap.sites.first else { store.push(.newCompany); return }
            guard let result = store.act({ (e: inout GameEngine) -> ChainCloseResult in e.closeChainGap(recipeID: gap.recipeID, site: site) }) else { return }
            switch result {
            case .ok(let line):
                MBHaptics.play(.sealThud)
                store.show("The line is set up. Add workers to start it.", tone: "good")
                store.push(.factory(line))
            case .notEnoughCash:
                MBHaptics.play(.refuse)
                store.show("Not enough money for the machine.", tone: "warn")
            case .refused(let why):
                MBHaptics.play(.refuse)
                store.show(why, tone: "warn")
            }
        }
    }
}

struct ChainSupplyTerms: Identifiable, Hashable {
    var companyID: Int
    var good: GoodID
    var buyerName: String
    var goodName: String
    var deal: ChainDealRead
    var id: String { "\(companyID)-\(good.rawValue)-\(deal.sellerID)" }

    static func == (a: ChainSupplyTerms, b: ChainSupplyTerms) -> Bool { a.id == b.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }

    var weekly: String { "\(deal.weeklyUnits) \(deal.unitName)" }
    var weeklyMoney: Double { Double(deal.weeklyUnits) * deal.unitPrice }

    func rows(money: (Double) -> String, unit: (Double) -> String) -> [ContractRowLine] {
        [ContractRowLine("Each week", weekly + " of " + goodName.lowercased()),
         ContractRowLine("Price today", unit(deal.unitPrice) + " each, plus delivery"),
         ContractRowLine("About, each week", money(weeklyMoney)),
         ContractRowLine("You pay today", money(0)),
         ContractRowLine("For", Figures.counted(SupplierRules.termWeeks, "week", "weeks"))]
    }

    var clauses: [ContractClause] {
        [ContractClause(lead: "Every week", text: "\(deal.sellerName) sends \(weekly) to \(buyerName)."),
         ContractClause(lead: "You pay", text: "for each delivery, at the price \(deal.sellerName) asks on that day."),
         ContractClause(lead: "It renews", text: "after \(Figures.counted(SupplierRules.termWeeks, "week", "weeks")) on the same terms."),
         ContractClause(lead: "To stop,", text: "give \(Figures.counted(SupplierRules.noticeWeeks, "week's", "weeks'")) notice.")]
    }
}

struct ChainSupplyContractPage: View {
    let terms: ChainSupplyTerms
    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var signing = ContractSigning()
    @State private var stamped = false

    var body: some View {
        PaperSignPage(title: "Supply contract", heading: "Weekly supply of \(terms.goodName.lowercased())") {
            (Text("Between ") + Text(terms.deal.sellerName).bold() + Text(", the supplier, and ") + Text(terms.buyerName).bold() + Text(", the buyer."))
                .mbFace(14, 400, MB.ink, .title)
                .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 0) {
                ForEach(terms.rows(money: { (v: Double) -> String in store.amount(v) }, unit: { (v: Double) -> String in store.unitPrice(v) })) { (l: ContractRowLine) in
                    PaperRow(line: l)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("chain-contract-terms")
            ForEach(Array(terms.clauses.enumerated()), id: \.element.id) { (index: Int, clause: ContractClause) in
                PaperClause(number: index + 1, clause: clause)
            }
            HStack(spacing: MB.Space.s) {
                Text("Draw your signature").mbFace(14, 600, MB.ink, .title)
                Spacer(minLength: MB.Space.s)
                Button("Start over") { signing.ink = SignatureInk() }
                    .mbFace(13, 600, MB.brass)
                    .frame(minHeight: MB.Space.touch)
                    .disabled(signing.signed)
                    .accessibilityIdentifier("chain-contract-clear")
            }
            if signing.signed {
                PaperSignature(ink: signing.ink)
                    .overlay { if stamped { PaperStamp().mbSealLand(true) } }
                    .accessibilityIdentifier("chain-contract-stamped")
            } else {
                MBSignaturePad(ink: $signing.ink)
                    .mbPaperInk()
            }
            Button("Sign the contract") { sign() }
                .buttonStyle(BuildButtonStyle())
                .disabled(!signing.canSign)
                .accessibilityIdentifier("chain-contract-sign")
        }
    }

    private func sign() {
        var refusal: String?
        let row: SupplierContractRow? = signing.sign { () -> SupplierContractRow? in
            let choice: SupplierChoice? = store.act { (e: inout GameEngine) -> SupplierChoice in
                e.supplierChoose(companyID: terms.companyID, good: terms.good, sellerID: terms.deal.sellerID)
            }
            switch choice {
            case .signed(let row)?: return row
            case .refused(let why)?: refusal = why; return nil
            case nil: return nil
            }
        }
        guard row != nil else {
            if let refusal {
                MBHaptics.play(.refuse)
                store.show(refusal, tone: "warn")
            }
            return
        }
        MBSound.play(.signature)
        Task { @MainActor in
            await MBMotion.sleep(MBMotion.medium)
            stamped = true
            await MBMotion.sleep(MBMotion.sweep)
            MBHaptics.play(.sealThud)
            store.show("\(terms.deal.sellerName) now sends it every week.", tone: "good")
            dismiss()
        }
    }
}
