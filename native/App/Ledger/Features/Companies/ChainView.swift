import SwiftUI
import GameCore
import Countries
import Finance
import Businesses
import Events
import Simulation

struct ChainView: View {
    @Environment(GameStore.self) var store
    @Environment(\.dismiss) private var dismiss
    var chainID: Int
    @State private var pending: PendingAction?
    @State private var renaming = false
    @State private var newName = ""
    @State private var part: ChainPart = .stores

    enum ChainPart: String, CaseIterable, Hashable { case stores = "Locations", people = "Managers and rules", growth = "Growth" }

    @ViewBuilder private func partBody(_ p: ChainPart, _ e: GameEngine, _ sum: Chains.Summary, _ cur: Currency) -> some View {
        switch p {
        case .stores:
            ChainHeadOffice(engine: e, chainID: sum.id)
            ChainFigures(summary: sum, currency: cur)
            ChainAttention(engine: e, summary: sum, currency: cur, pending: $pending)
            ChainStoreComparison(engine: e, summary: sum, currency: cur)
        case .people:
            ChainStaffShortages(engine: e, chainID: sum.id)
            ExecutivePosts(engine: e, chainID: sum.id)
            NavigationLink { ChainRulesScreen(chainID: sum.id) } label: {
                CardRow(glyph: Glyph.settings, title: "Chain rules", subtitle: "Prices, ordering, pay and marketing for every store")
            }.buttonStyle(PressableStyle())
            boardLink(e, sum)
        case .growth:
            FranchisingEntry(companyID: sum.franchisingCompanyID ?? sum.stores.first?.id ?? 0)
            ChainSupplyOverview(engine: e, summary: sum, currency: cur)
            ChainAddLocation(engine: e, summary: sum, currency: cur)
            ChainJoin(engine: e, summary: sum)
        }
    }

    var body: some View {
        if let e = store.engine, let sum = e.chainSummary(id: chainID), let first = sum.stores.first.flatMap({ e.state.company($0.id) }) {
            let cur = e.currency(for: first)
            VStack(spacing: 0) {
                SegmentedPill(items: ChainPart.allCases, title: { $0.rawValue }, selection: $part)
                    .padding(.horizontal, Theme.Space.margin).padding(.top, Theme.Space.s).padding(.bottom, Theme.Space.m)
                    .frame(maxWidth: 1100).frame(maxWidth: .infinity)
                SegmentPager(items: ChainPart.allCases, selection: $part) { (p: ChainPart) in
                    ScrollView {
                        VStack(alignment: .leading, spacing: Theme.Space.xl) {
                            partBody(p, e, sum, cur)
                        }
                        .environment(\.insideCard, true)
                        .padding(.horizontal, Theme.Space.margin).padding(.bottom, Theme.Space.page)
                        .frame(maxWidth: 1100).frame(maxWidth: .infinity)
                    }
                    .scrollIndicators(.hidden).noSidewaysDrag()
                    .scrollDismissesKeyboard(.interactively)
                }
            }
            .ledgerBackground()
            .appScreen(title: sum.name, subtitle: subtitle(e, sum), tab: .group) {
                SmallOutlineButton(title: "Rename") { newName = sum.name; renaming = true }
            }
            .mbConfirm($pending)
            .mbSheet(isPresented: $renaming, title: "Rename the chain", detent: .fit) {
                renamePopup(sum, cur)
            }
        } else {
            MBScroll {
                MBEmptyState(drawing: .glyph(.emptyNetwork), title: "This chain no longer exists.", actionTitle: "Back to Group", action: { dismiss() })
                    .frame(maxWidth: .infinity, minHeight: 360)
                    .padding(.top, MB.Space.xxl)
                    .accessibilityIdentifier("empty-network")
            }
            .mbScreen(title: "Chain", showsBack: true)
        }
    }

    private func renamePopup(_ sum: Chains.Summary, _ cur: Currency) -> some View {
        PopupBody {
            VStack(alignment: .leading, spacing: PopupSpace.block) {
                Text("New signs about \(cur.tidyShort(cur.scaledPrice(40000))) a store \u{00B7} some awareness is lost")
                    .popupText(.subtitle)
                TextField("New name", text: $newName)
                    .popupField()
                    .accessibilityIdentifier("chain-rename-field")
                PopupFooter(action: "Rename", onCancel: { renaming = false }, onAction: { renaming = false; rename(sum, cur) })
            }
        }
    }

    private func subtitle(_ e: GameEngine, _ sum: Chains.Summary) -> String {
        let cities: Int = Set(sum.stores.map { $0.cityName }).count
        let trade: String = e.data.catalog[sum.tradeID]?.name ?? "Chain"
        let storeWord: String = sum.stores.count == 1 ? "store" : "stores"
        let cityWord: String = cities == 1 ? "city" : "cities"
        return "\(trade) · \(sum.stores.count) \(storeWord) in \(cities) \(cityWord)"
    }

    @ViewBuilder private func boardLink(_ e: GameEngine, _ sum: Chains.Summary) -> some View {
        let key = "ch:\(sum.id)"
        if e.boardIsActive(key: key) {
            MoreBlock("Board") {
                NavigationLink { BoardView(key: key) } label: {
                    HStack(spacing: Theme.Space.m) {
                        IconCircle(glyph: Glyph.achievements, size: 34)
                        BoardLinkRow(engine: e, key: key)
                    }
                }.buttonStyle(PressableStyle())
            }
        }
    }

    private func rename(_ sum: Chains.Summary, _ cur: Currency) {
        let name = newName
        switch store.act({ $0.renameChain(chainID: sum.id, to: name) }) {
        case .ok?: store.show("The chain is now called \(name.trimmingCharacters(in: .whitespaces)).", tone: "good")
        case .tooShort?: store.show("Choose a different name of at least two letters.", tone: "warn")
        case .nameTaken?: store.show("Another of your chains has that name.", tone: "warn")
        case .notEnoughCash?: MBHaptics.play(.refuse); store.show("A store does not have the cash for new signs.", tone: "warn")
        default: store.show("The chain could not be renamed.", tone: "warn")
        }
    }
}

struct ChainFigures: View {
    var summary: Chains.Summary
    var currency: Currency

    private var items: [KeyFigures.Item] {
        let r = summary.reach
        let rebate: String = String(format: "%.1f%%", r.rebate * 100)
        return [
            .init(label: "Staff", value: "\(summary.staff)"),
            .init(label: "Reach", value: r.label, sub: "\(r.outlets) outlets"),
            .init(label: "Buying discount", value: rebate, sub: "of cost of sales"),
            .init(label: "Franchise units", value: "\(summary.franchiseUnits)"),
        ]
    }

    var body: some View {
        let r = summary.reach
        let reachNote: String = r.nextAt > 0 ? "At \(r.nextAt) outlets: wider name, more demand, cheaper goods." : "A worldwide name."
        VStack(alignment: .leading, spacing: Theme.Space.l) {
            VStack(alignment: .leading, spacing: Theme.Space.xxs) {
                Text("Profit a month").textStyle(.label, tint: Theme.inkFaint)
                Text(currency.tidyShort(summary.profit)).textStyle(.display, tint: summary.profit < 0 ? Theme.loss : nil)
                    .lineLimit(1).minimumScaleFactor(0.6)
                Text("on revenue of \(currency.tidyShort(summary.revenue)) a month").textStyle(.caption, tint: Theme.inkSoft).lineLimit(1)
            }
            .accessibilityElement(children: .combine)
            FigureRow(items: items, columns: 2, combineCells: true)
            VStack(alignment: .leading, spacing: Theme.Space.xs) {
                RateBar(label: "Name known by", fraction: r.awarenessCap / 100, word: StandingWords.awareness(r.awarenessCap))
                Text(reachNote).textStyle(.caption, tint: Theme.inkFaint)
            }
        }
    }
}

struct ChainAttention: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var summary: Chains.Summary
    var currency: Currency
    @Binding var pending: PendingAction?

    var body: some View {
        let losing = summary.stores.filter { $0.status == .open && $0.profit < 0 }
        let unmanaged = summary.stores.filter { $0.status == .open && $0.managerName == nil }
        let boardItems = engine.boardOpenDecisions(key: "ch:\(summary.id)")
        let applicants = summary.franchisingCompanyID.map { engine.franchiseApplicants(companyID: $0).count } ?? 0
        let total: Int = (losing.isEmpty ? 0 : 1) + (unmanaged.isEmpty ? 0 : 1) + (boardItems > 0 ? 1 : 0) + (applicants > 0 ? 1 : 0)
        if total > 0 {
            MoreBlock(title: "Things to check", card: false, trailing: { RedBubble(count: total, size: .small) }) {
                if !losing.isEmpty {
                    line("\(losing.count) of \(summary.stores.count) stores lost money last month", losing.prefix(4).map { $0.name }.joined(separator: ", ") + (losing.count > 4 ? "…" : "") + ". Compare them below.", glyph: Glyph.warning, tint: Theme.loss)
                }
                if !unmanaged.isEmpty {
                    line("\(unmanaged.count) \(unmanaged.count == 1 ? "store has" : "stores have") no store manager", "You run \(unmanaged.count == 1 ? "it" : "them") yourself. Hire one in the store's Team, or let a chain manager fill them.", glyph: Glyph.person, tint: Theme.caution)
                }
                if boardItems > 0 {
                    NavigationLink { BoardView(key: "ch:\(summary.id)") } label: {
                        CardRow(glyph: Glyph.achievements, title: "The board has \(boardItems) \(boardItems == 1 ? "item" : "items") to decide", subtitle: "Approve or decline at the board.", badge: boardItems)
                    }.buttonStyle(PressableStyle())
                }
                if applicants > 0 {
                    line("\(applicants) franchise \(applicants == 1 ? "applicant is" : "applicants are") waiting", "Talk to them under Franchise your concept below.", glyph: Glyph.hire, tint: Theme.gain)
                }
            }
        }
    }

    private func line(_ title: String, _ sub: String, glyph: String, tint: Color) -> some View {
        EntityCard {
            HStack(alignment: .top, spacing: Theme.Space.m) {
                IconCircle(glyph: glyph, size: 34, tint: tint)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).textStyle(.body, tint: tint, weight: .medium)
                    Text(sub).textStyle(.caption, tint: Theme.inkSoft).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
        }
    }
}

struct ChainStoreComparison: View {
    enum Sort: String, CaseIterable, Hashable { case profit = "Profit", revenue = "Revenue", city = "City", name = "Name" }
    @Environment(GameStore.self) var store
    @State private var pending: PendingAction?
    var engine: GameEngine
    var summary: Chains.Summary
    var currency: Currency
    @State private var sort: Sort = .profit
    @State private var query = ""
    @State private var showAll = false
    @State private var openRulesFor: Int?
    @State private var freshStores: Set<Int> = []

    private let pageSize = 12

    var body: some View {
        let all = sorted(summary.stores.filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) || $0.cityName.localizedCaseInsensitiveContains(query) })
        let shown = showAll || query.count > 0 ? all : Array(all.prefix(pageSize))
        MoreBlock(title: "Locations", card: false, trailing: { Text("\(summary.stores.count)").textStyle(.caption, tint: Theme.inkFaint) }) {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                if summary.stores.count > 1 {
                    SegmentedPill(items: Sort.allCases, title: { $0.rawValue }, selection: $sort)
                }
                if summary.stores.count > pageSize {
                    Card(padding: Theme.Space.m, radius: Theme.Radius.table, fill: Theme.inset) {
                        HStack(spacing: Theme.Space.s) {
                            GlyphView(glyph: Glyph.search, size: 16, weight: 1.5, tint: Theme.ivoryFaint)
                            TextField("Search locations or cities", text: $query).textFieldStyle(.plain).font(.system(size: 14))
                        }
                    }
                }
                if all.isEmpty { NoteCard(text: "No location matches.", glyph: Glyph.search) }
                if sort == .city {
                    let cities = Array(Set(shown.map { $0.cityName })).sorted()
                    ForEach(cities, id: \.self) { city in
                        let list = shown.filter { $0.cityName == city }
                        HStack {
                            Text(city).capsLabel(Theme.ivoryFaint)
                            Spacer()
                            Text("\(list.count) · \(currency.tidyShort(list.reduce(0) { $0 + $1.profit })) / mo").textStyle(.caption, tint: Theme.inkFaint, numeric: true)
                        }.padding(.top, Theme.Space.s)
                        ForEach(list) { s in row(s) }
                    }
                } else {
                    ForEach(shown) { (s: Chains.StoreLine) in row(s) }
                }
                if all.count > shown.count {
                    QuietButton(title: "Show all \(all.count) locations") { showAll = true }
                }
            }
            .orgArrivals(summary.stores.map { $0.id }, fresh: $freshStores)
        }
        .mbConfirm($pending)
    }

    private func askClose(_ id: Int) {
        guard let p = engine.branchClosurePlan(storeID: id) else { store.show("This store cannot be closed as a branch.", tone: "warn"); return }
        var lines: [String] = ["Stock and equipment go to \(p.receiverName)."]
        if !p.transfers.isEmpty { lines.append("\(p.transfers.count.peopleText) move to other stores.") }
        if p.redundancies > 0 { lines.append("\(p.redundancies.peopleText) made redundant (\(currency.tidyShort(p.redundancyPay))).") }
        let net: String = p.net >= 0 ? "The chain gets about \(currency.tidyShort(p.net))." : "It costs the chain about \(currency.tidyShort(-p.net))."
        lines.append(net)
        pending = PendingAction(title: "Close \(p.storeName)?", message: lines.joined(separator: " "), button: "close the branch", destructive: true) {
            switch store.act({ $0.closeBranch(storeID: id) }) {
            case .success(let done)?: store.show("\(done.storeName) is closed. Its people and stock went to \(done.receiverName).", tone: "good")
            case .failure(.votedDown(let pct))?: MBHaptics.play(.refuse); store.outcome(chosen: "Close the branch", result: "The co-owners voted it down: \(pct)% of the shares were for it. \(p.storeName) stays open.")
            case .failure(let why)?: MBHaptics.play(.refuse); store.show(why.text, tone: "warn")
            case nil: break
            }
        }
    }

    private func askSell(_ id: Int) {
        guard let q = engine.branchSaleQuote(storeID: id) else { store.show("This store cannot be sold as a branch.", tone: "warn"); return }
        let msg: String = "A buyer pays \(currency.tidyShort(q.price)) into \(q.receiverName). \(q.staffGoing.peopleText) go with it; it made \(currency.tidyShort(q.yearlyProfit)) in the last year."
        pending = PendingAction(title: "Sell \(q.storeName)?", message: msg, button: "sell the branch", destructive: true) {
            switch store.act({ $0.sellBranch(storeID: id) }) {
            case .success(let done)?: store.show("\(done.storeName) is sold for \(currency.tidyShort(done.price)).", tone: "good")
            case .failure(let why)?: MBHaptics.play(.refuse); store.show(why.text, tone: "warn")
            case nil: break
            }
        }
    }

    private func sorted(_ l: [Chains.StoreLine]) -> [Chains.StoreLine] {
        switch sort {
        case .profit: return l.sorted { $0.profit > $1.profit }
        case .revenue: return l.sorted { $0.revenue > $1.revenue }
        case .city: return l.sorted { ($0.cityName, $0.name) < ($1.cityName, $1.name) }
        case .name: return l.sorted { $0.name < $1.name }
        }
    }

    @ViewBuilder private func row(_ s: Chains.StoreLine) -> some View {
        let nodes: [StructureNode] = store.memo("structureTree") { (e: GameEngine) -> [StructureNode] in e.structureTree() } ?? []
        let node: StructureNode? = nodes.first(where: { (n: StructureNode) -> Bool in n.id == "loc:\(s.id)" })
        let person: Person? = node?.runnerPersonID.flatMap { (id: Int) -> Person? in engine.state.people[id] }
        let isNew: Bool = freshStores.contains(s.id)
        let isHead: Bool = summary.stores.first?.id == s.id
        EntityCard {
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                ChainLocationCard(line: s, place: ChainWords.place(s, brand: summary.name), tradeID: summary.tradeID, isHead: isHead,
                                  health: node?.health, action: node?.primaryAction ?? .open,
                                  runnerName: node?.runnerName ?? s.managerName, runnerRole: person?.role, runnerFace: person?.faceKey,
                                  profitText: currency.tidyShort(s.profit), revenueText: currency.tidyShort(s.revenue),
                                  canLeave: engine.isBranch(companyID: s.id), rulesOpen: openRulesFor == s.id,
                                  onRules: { openRulesFor = openRulesFor == s.id ? nil : s.id },
                                  onSell: { askSell(s.id) }, onClose: { askClose(s.id) })
                if openRulesFor == s.id { StoreRules(engine: engine, storeID: s.id) }
            }
        }
        .orgEdge(isNew ? Theme.gold : nil)
        .orgConnector(isNew)
        .orgPin(isNew)
        .transition(AnyTransition.orgRow)
    }
}

/// The one screen for chain-wide rules: what stores charge, order, pay and spend on marketing.
struct ChainRulesScreen: View {
    @Environment(GameStore.self) var store
    @Environment(\.dismiss) private var dismiss
    var chainID: Int

    var body: some View {
        if let e = store.engine, let sum = e.chainSummary(id: chainID) {
            SettingsPage(title: "Chain rules", subtitle: sum.name, tab: .group) {
                ChainRulesSection(engine: e, chainID: chainID)
            }
        } else {
            MBScroll {
                MBEmptyState(drawing: .glyph(.emptyNetwork), title: "This chain no longer exists.", actionTitle: "Back to Group", action: { dismiss() })
                    .frame(maxWidth: .infinity, minHeight: 360)
                    .padding(.top, MB.Space.xxl)
                    .accessibilityIdentifier("empty-network")
            }
            .mbScreen(title: "Chain", showsBack: true)
        }
    }
}

struct ChainRulesSection: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var chainID: Int
    @State private var pending: PendingAction?
    @State private var flow: JVCallFlow?

    private var rules: JSONValue { engine.chainRules(chainID: chainID) }
    private var board: Company? { engine.jvBoardCompany(chainID: chainID) }

    // With co-owners a rule change becomes a proposal; returns false when the caller should apply it directly.
    private func propose(_ rule: String, number: Double = 0, text: String = "", label: String) -> Bool {
        guard let b = board else { return false }
        flow = JVCallFlow(store: store, proposal: BoardProposal(companyID: b.id, boardName: b.name, change: .setting(JointVenture.Setting(chainID: chainID, rule: rule, number: number, text: text, label: label)),
                                                                 title: label, effect: "If it passes it holds for every store in the group."))
        return true
    }

    var body: some View {
        MoreBlock("Rules for every store") {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                if let b = board {
                    Text("\(b.name) has co-owners, so a rule change is a proposal the owners vote on.").textStyle(.caption, tint: Theme.inkSoft).fixedSize(horizontal: false, vertical: true)
                }
                Text("Prices").textStyle(.caption, tint: Theme.inkSoft)
                priceRule
                Text("Ordering").textStyle(.caption, tint: Theme.inkSoft)
                orderingRule
                Text("Pay").textStyle(.caption, tint: Theme.inkSoft)
                payRule
                Text("Marketing").textStyle(.caption, tint: Theme.inkSoft)
                marketingRule
                knobRules
            }
        }
        .mbConfirm($pending)
        .fullScreenCover(item: $flow) { (f: JVCallFlow) in JVCallTalkView(flow: f) }
    }

    private var priceRule: some View {
        let levels: [Double] = [-1.0, 0.0, 1.0]
        let names: [String] = ["Cheaper", "Market price", "Premium"]
        let now: Double = rules["price"].double
        let nearest: Double = levels.min(by: { abs($0 - now) < abs($1 - now) }) ?? 0
        let binding = Binding<Double>(get: { nearest }, set: { (v: Double) in
            let word: String = names[levels.firstIndex(of: v) ?? 1]
            let label: String = "Chain price rule: \(word.lowercased())"
            if propose("price", number: v, label: label) { return }
            let r = store.act { $0.setChainRule(chainID: chainID, rule: .price(v)) }
            store.settle(r, label + ".")
        })
        return SegmentedPill(items: levels, title: { names[levels.firstIndex(of: $0) ?? 1] }, selection: binding)
    }

    private var orderingRule: some View {
        let names: [String] = ["Lean", "Balanced", "Generous"]
        let binding = Binding<Int>(get: { rules["stockPol"].int }, set: { (v: Int) in
            let label: String = "Chain ordering rule: \(names[min(2, max(0, v))].lowercased())"
            if propose("stock", number: Double(v), label: label) { return }
            let r = store.act { $0.setChainRule(chainID: chainID, rule: .stockPolicy(v)) }
            store.settle(r, label + ".")
        })
        return SegmentedPill(items: [0, 1, 2], title: { names[$0] }, selection: binding)
    }

    private var payRule: some View {
        let steps: [Double] = [0.0, 0.05]
        let labels: [String] = ["Market pay", "5% above market"]
        let now: Double = rules["pay"].double
        let nearest: Double = now >= 0.025 ? 0.05 : 0.0
        let binding = Binding<Double>(get: { nearest }, set: { (v: Double) in
            let label: String = v == 0 ? "Chain pay rule: market pay" : "Chain pay rule: 5% above market"
            if propose("pay", number: v, label: label) { return }
            let r = store.act { $0.setChainRule(chainID: chainID, rule: .pay(v)) }
            store.settle(r, label + ".")
        })
        return SegmentedPill(items: steps, title: { labels[steps.firstIndex(of: $0) ?? 0] }, selection: binding)
    }

    private var marketingRule: some View {
        let labels: [String: String] = ["own": "Each store", "normal": "Chain-wide", "heavy": "Heavy"]
        let raw: String = rules["mkt"].string
        let shown: String = (raw.isEmpty || raw == "own") ? "own" : (raw == "heavy" ? "heavy" : "normal")
        let binding = Binding<String>(get: { shown }, set: { (v: String) in
            let label: String = v == "own" ? "Each store runs its own marketing" : "Chain marketing rule: \((labels[v] ?? v).lowercased())"
            if propose("marketing", text: v, label: label) { return }
            let r = store.act { $0.setChainRule(chainID: chainID, rule: .marketing(v)) }
            store.settle(r, label + ".")
        })
        return SegmentedPill(items: ["own", "normal", "heavy"], title: { labels[$0] ?? $0 }, selection: binding)
    }

    @ViewBuilder private var knobRules: some View {
        if let trade = engine.chainTrade(chainID: chainID) {
            ForEach(trade.knobs, id: \.id) { knob in knobStandard(knob, rules["knob"][knob.id]) }
        }
    }

    private func knobStandard(_ knob: Knob, _ current: JSONValue) -> some View {
        let cur = engine.homeCurrency
        return VStack(alignment: .leading, spacing: Theme.Space.xs) {
            Text(knob.name).textStyle(.caption, tint: Theme.inkSoft)
            WrapRow {
                Group {
                    Button("Each store decides") {
                        if current.isNull { return }
                        if propose("knobFree", text: knob.id, label: "\(knob.name) is each store's choice") { return }
                        pending = PendingAction(title: "Leave \(knob.name) to each store?", message: "Stores keep what they sell by now and can change it themselves, each paying its own changeover.", button: "Leave to stores") {
                            store.settle(store.act { $0.releaseChainKnob(chainID: chainID, knob: knob.id) }, "\(knob.name) is now each store's choice.", same: "\(knob.name) was already each store's choice.", tone: "good")
                        }
                    }.buttonStyle(TinyButtonStyle(tint: current.isNull ? Theme.gold : Theme.ivoryMuted))
                    ForEach(Array(knob.options.enumerated()), id: \.offset) { i, o in
                        if knob.isMulti {
                            let on = !current.isNull && current.int & (1 << i) != 0
                            Button((on ? "In: " : "") + o.name) { askStandard(knob, Knobs.mask(current.isNull ? 0 : current.int, option: i, on: !on), cur) }
                                .buttonStyle(TinyButtonStyle(tint: on ? Theme.gold : Theme.ivoryMuted))
                        } else {
                            Button(o.name) { askStandard(knob, i, cur) }.buttonStyle(TinyButtonStyle(tint: !current.isNull && current.int == i ? Theme.gold : Theme.ivoryMuted))
                        }
                    }
                }
            }
            let exceptions = engine.chainKnobExceptions(chainID: chainID, knob: knob.id)
            if !exceptions.isEmpty {
                let names: String = exceptions.map { ex in ex.storeName + " (" + optionNames(knob, ex.value) + ")" }.joined(separator: "; ")
                HStack(alignment: .top, spacing: Theme.Space.s) {
                    GlyphView(glyph: Glyph.warning, size: 14, weight: 1.5, tint: Theme.caution)
                    Text("\(exceptions.count) store\(exceptions.count == 1 ? "" : "s") could not follow yet and keep what they have: " + names + ".")
                        .font(.system(size: 11.5)).foregroundStyle(Theme.caution).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func optionNames(_ knob: Knob, _ value: Int) -> String {
        if knob.isMulti {
            let on = knob.options.enumerated().filter { value & (1 << $0.offset) != 0 }.map { $0.element.name }
            return on.isEmpty ? "no add-ons" : on.joined(separator: ", ")
        }
        return knob.options.indices.contains(value) ? knob.options[value].name : "-"
    }

    private func askStandard(_ knob: Knob, _ option: Int, _ cur: Currency) {
        guard let plan = engine.chainKnobPlan(chainID: chainID, knob: knob.id, value: option) else { return }
        let name = optionNames(knob, option)
        if propose("knob", number: Double(option), text: knob.id, label: "\(name) is the chain standard for \(knob.name.lowercased())") { return }
        let head: String = knob.isMulti ? "Every store offers exactly these add-ons from now on and cannot choose otherwise: \(name)." : "Every store sells by \(name) from now on and cannot choose otherwise."
        var lines: [String] = [head]
        if plan.changing == 0 && plan.exceptions == 0 { lines.append("Every store already does.") }
        else {
            lines.append("\(plan.changing) store\(plan.changing == 1 ? "" : "s") change over: \(cur.tidyShort(plan.totalCost)) in all, paid by the stores, with a few weeks at reduced capacity each.")
            if plan.exceptions > 0 { lines.append("\(plan.exceptions) cannot right now and keep what they have: " + plan.lines.filter { $0.changes && $0.reason != nil }.map { "\($0.storeName) (\($0.reason ?? ""))" }.joined(separator: "; ")) }
        }
        lines.append("No guarantee: it can win or lose customers and margin.")
        pending = PendingAction(title: "Make \(name) the chain standard?", message: lines.joined(separator: "\n"), button: plan.totalCost > 0 ? "Change for \(cur.tidyShort(plan.totalCost))" : "Set standard", amount: plan.totalCost, currency: cur) {
            if let done = store.act({ $0.setChainKnob(chainID: chainID, knob: knob.id, value: option) }) {
                store.show("\(name) is the standard. \(done.changing) changed over, \(done.exceptions) could not.", tone: done.exceptions > 0 ? "warn" : "good")
            }
        }
    }
}

struct ChainJoin: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var summary: Chains.Summary

    var body: some View {
        let join = engine.companiesThatCanJoin(chainID: summary.id)
        if !join.isEmpty {
            MoreBlock("Add your other \((engine.data.catalog[summary.tradeID]?.name ?? "").lowercased()) companies", card: false) {
                VStack(alignment: .leading, spacing: Theme.Space.m) {
                    ForEach(join, id: \.id) { (c: Company) in
                        EntityCard {
                            HStack(spacing: Theme.Space.m) {
                                ThumbnailView(kind: .trade, key: c.type, size: 34, glyph: Glyph.home)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(c.name).textStyle(.body, tint: Theme.ink, weight: .medium)
                                    Text(engine.cityName(c)).textStyle(.caption, tint: Theme.inkFaint)
                                }
                                Spacer()
                                Button("Add") { add(c, rename: false) }.buttonStyle(TinyButtonStyle())
                                Button("Add, rename") { add(c, rename: true) }.buttonStyle(TinyButtonStyle())
                            }
                        }
                    }
                }
            }
        }
    }

    private func add(_ c: Company, rename: Bool) {
        store.act { $0.joinChain(chainID: summary.id, companyID: c.id, rename: rename) }
        if store.engine?.chainSummary(containing: c.id)?.id == summary.id { store.show("\(c.name) is now a store of \(summary.name).", tone: "good") }
        else { MBHaptics.play(.refuse); store.show("\(c.name) could not join the chain.", tone: "warn") }
    }
}
