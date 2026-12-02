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
    @State private var rippleCount = 0
    @State private var boardKey: ChainBoardRoute?
    @State private var storeSort: ChainStoreComparison.Sort = .profit
    @State private var worstRequest = 0

    enum ChainPart: String, CaseIterable, Hashable { case stores = "Locations", people = "Managers and rules", growth = "Growth" }

    @ViewBuilder private func partBody(_ p: ChainPart, _ e: GameEngine, _ sum: Chains.Summary, _ cur: Currency) -> some View {
        switch p {
        case .stores:
            ChainHeadOffice(engine: e, summary: sum)
            ChainFigures(summary: sum, currency: cur)
            ChainAttention(engine: e, summary: sum, currency: cur, pending: $pending, onLosing: showWorst, onBoard: { boardKey = ChainBoardRoute(key: "ch:\(sum.id)") })
            ChainStoreComparison(engine: e, summary: sum, currency: cur, sort: $storeSort, pending: $pending)
        case .people:
            ChainStaffShortages(engine: e, chainID: sum.id)
            ExecutivePosts(engine: e, chainID: sum.id)
            NavigationLink { ChainRulesScreen(chainID: sum.id) } label: {
                MBRow(title: "Chain rules", subtitle: "Prices, ordering, pay and marketing for every store", chevron: true) {
                    MBIconView(.settings, size: 20, color: MB.brass).frame(width: 36, height: 36).mbWell()
                }
            }
            .buttonStyle(MBRowButtonStyle())
            boardLink(e, sum)
        case .growth:
            if let franchiseID = sum.franchisingCompanyID ?? sum.stores.first?.id {
                FranchisingEntry(companyID: franchiseID)
            }
            ChainSupplyOverview(engine: e, summary: sum, currency: cur, onRuleChanged: { rippleCount += 1 })
            ChainAddLocation(engine: e, summary: sum, currency: cur)
            ChainJoin(engine: e, summary: sum)
        }
    }

    var body: some View {
        if let e = store.engine, let sum = e.chainSummary(id: chainID), let first = sum.stores.first.flatMap({ e.state.company($0.id) }) {
            let cur = e.currency(for: first)
            VStack(spacing: MB.Space.m) {
                ChainNetworkCard(chainID: chainID, ripple: rippleCount)
                    .padding(.horizontal, MB.Space.page)
                MBSegmented(selection: $part, items: ChainPart.allCases, title: { $0.rawValue }, style: .tabs, label: "Chain part")
                    .padding(.horizontal, MB.Space.page)
                SegmentPager(items: ChainPart.allCases, selection: $part) { (p: ChainPart) in
                    ScrollViewReader { proxy in
                        ScrollView {
                            LazyVStack(alignment: .leading, spacing: MB.Space.l) {
                                partBody(p, e, sum, cur)
                            }
                            .padding(.horizontal, MB.Space.page).padding(.bottom, MB.Space.xl)
                        }
                        .scrollIndicators(.hidden).noSidewaysDrag()
                        .scrollDismissesKeyboard(.interactively)
                        .onChange(of: worstRequest) { _, _ in
                            guard p == .stores, let worst = sum.stores.min(by: { $0.profit < $1.profit }) else { return }
                            withAnimation(MBMotion.enter) { proxy.scrollTo(ChainStoreComparison.rowID(worst.id), anchor: .center) }
                        }
                    }
                }
            }
            .animation(MBMotion.fade, value: sum.name)
            .mbScreen(title: sum.name, subtitle: subtitle(e, sum), showsBack: true) {
                MBRoundButton(icon: .edit, label: "Rename the chain") { newName = sum.name; renaming = true }
            }
            .mbConfirm($pending)
            .mbSheet(isPresented: $renaming, title: "Rename the chain", detent: .fit) {
                renameSheet(sum, cur)
            }
            .navigationDestination(item: $boardKey) { route in BoardView(key: route.key) }
        } else {
            MBScroll {
                MBEmptyState(drawing: .emptyNetwork, title: "This chain no longer exists.", actionTitle: "Back to Group", action: { dismiss() })
                    .frame(maxWidth: .infinity, minHeight: 360)
                    .padding(.top, MB.Space.xxl)
                    .accessibilityIdentifier("empty-network")
            }
            .mbScreen(title: "Chain", showsBack: true)
        }
    }

    private func showWorst() {
        part = .stores
        storeSort = .profit
        worstRequest += 1
    }

    private func renameSheet(_ sum: Chains.Summary, _ cur: Currency) -> some View {
        let cost: Double = cur.scaledPrice(40000) * Double(max(1, sum.stores.count))
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            MBField(text: $newName)
                .accessibilityIdentifier("chain-rename-field")
            Text("New signs about \(cur.tidyShort(cur.scaledPrice(40000))) a store · some awareness is lost").mbText(.caption, color: MB.inkSoft)
            Button("Rename for \(cur.tidyShort(cost))") { renaming = false; rename(sum) }
                .buttonStyle(MBPrimaryButtonStyle(size: .regular))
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
            Button { boardKey = ChainBoardRoute(key: key) } label: {
                HStack(spacing: MB.Space.m) {
                    MBIconView(.boardTable, size: 20, color: MB.brass).frame(width: 36, height: 36).mbWell()
                    BoardLinkRow(engine: e, key: key)
                }
            }
            .buttonStyle(MBPressStyle())
            .padding(MB.Space.m)
            .mbCard()
        }
    }

    private func rename(_ sum: Chains.Summary) {
        let name = newName
        switch store.act({ $0.renameChain(chainID: sum.id, to: name) }) {
        case .ok?:
            MBHaptics.play(.stamp)
            store.show("The chain is now called \(name.trimmingCharacters(in: .whitespaces)).", tone: "good")
            rippleCount += 1
        case .tooShort?: store.show("Choose a different name of at least two letters.", tone: "warn")
        case .nameTaken?: store.show("Another of your chains has that name.", tone: "warn")
        case .notEnoughCash?: MBHaptics.play(.refuse); store.show("A store does not have the cash for new signs.", tone: "warn")
        default: store.show("The chain could not be renamed.", tone: "warn")
        }
    }
}

struct ChainBoardRoute: Hashable, Identifiable {
    var key: String
    var id: String { key }
}

private struct ChainTile: View {
    var label: String
    var value: String
    var sub: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(label).mbText(.caption, color: MB.inkSoft)
            Text(value).mbText(.cardFigure, color: MB.ink).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
            if !sub.isEmpty { Text(sub).mbText(.micro, color: MB.inkFaint).lineLimit(1) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(MB.Space.m)
        .mbWell()
        .accessibilityElement(children: .combine)
    }
}

struct ChainFigures: View {
    var summary: Chains.Summary
    var currency: Currency

    var body: some View {
        let r = summary.reach
        VStack(alignment: .leading, spacing: MB.Space.l) {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("Profit a month").mbText(.cardTitle, color: MB.ink)
                MBRollingFigure(value: summary.profit, currency: currency, role: .heroFigure, kind: .change)
                Text("on revenue of \(currency.tidyShort(summary.revenue)) a month").mbText(.caption, color: MB.inkSoft).lineLimit(1)
            }
            .accessibilityElement(children: .combine)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: MB.Space.s), GridItem(.flexible(), spacing: MB.Space.s)], spacing: MB.Space.s) {
                ChainTile(label: "Staff", value: "\(summary.staff)")
                ChainTile(label: "Buying discount", value: r.rebate.formatted(.percent.precision(.fractionLength(1))), sub: "of cost of sales")
                ChainTile(label: "Franchise units", value: "\(summary.franchiseUnits)")
            }
            HStack(alignment: .center, spacing: MB.Space.m) {
                ReachLadder(chainID: summary.id, reach: r)
                MBRingGauge(value: r.awarenessCap / 100, label: "Known by", tone: .brass, size: .s44)
            }
        }
        .padding(MB.Space.l)
        .mbCard()
    }
}

private struct ReachLadder: View {
    var chainID: Int
    var reach: Chains.Reach

    static let tiers: [(label: String, at: Int)] = [("Local", 1), ("Regional", 3), ("National", 10), ("International", 25), ("Worldwide", 60)]

    @State private var lit = -1
    @Environment(\.mbMotion) private var motion

    private var current: Int { Self.tiers.firstIndex { $0.label == reach.label } ?? 0 }
    private var count: Int { min(Self.tiers.count, current + 2) }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                Text(reach.label).mbText(.name, color: MB.ink)
                Spacer(minLength: 0)
                Text("\(reach.outlets)").mbText(.cardFigure, color: MB.ink).monospacedDigit()
            }
            HStack(spacing: MB.Space.xs) {
                ForEach(0..<count, id: \.self) { i in
                    Capsule()
                        .fill(i <= current ? MB.litBrass : MB.brass.opacity(0.10))
                        .overlay { Capsule().strokeBorder(i <= current ? Color.clear : MB.brassWashEdge, lineWidth: MB.Stroke.hair) }
                        .frame(height: 8)
                        .scaleEffect(y: lit == i ? 1.6 : 1)
                        .opacity(lit == i || i != current || lit < 0 ? 1 : 0)
                }
            }
            if current + 1 < Self.tiers.count {
                let next = Self.tiers[current + 1]
                Text("Next: \(next.label) name at \(next.at) outlets").mbText(.caption, color: MB.inkSoft)
            } else {
                Text("A worldwide name.").mbText(.caption, color: MB.inkSoft)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .onAppear(perform: celebrate)
    }

    private func celebrate() {
        let key = "reach.\(chainID)"
        let seen = EmpireSeenStore.lastSeen(key)
        guard current != seen else { return }
        EmpireSeenStore.markSeen(key, current)
        guard current > seen else { return }
        lit = current
        MBHaptics.play(.stamp)
        MBSound.play(.stamp)
        withAnimation(motion.reduceMotion ? MBMotion.fade : MBMotion.reward) { lit = current }
        Task {
            try? await Task.sleep(for: .milliseconds(600))
            withAnimation(MBMotion.enter) { lit = -1 }
        }
    }
}

struct ChainAttention: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var summary: Chains.Summary
    var currency: Currency
    @Binding var pending: PendingAction?
    var onLosing: () -> Void
    var onBoard: () -> Void

    var body: some View {
        let losing = summary.stores.filter { $0.status == .open && $0.profit < 0 }
        let unmanaged = summary.stores.filter { $0.status == .open && $0.managerName == nil }
        let boardItems = engine.boardOpenDecisions(key: "ch:\(summary.id)")
        let applicants = summary.franchisingCompanyID.map { engine.franchiseApplicants(companyID: $0).count } ?? 0
        let total: Int = (losing.isEmpty ? 0 : 1) + (unmanaged.isEmpty ? 0 : 1) + (boardItems > 0 ? 1 : 0) + (applicants > 0 ? 1 : 0)
        if total > 0 {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                HStack(spacing: MB.Space.s) {
                    Text("Things to check").mbText(.cardTitle, color: MB.ink)
                    MBBadge(count: total)
                    Spacer(minLength: 0)
                }
                if !losing.isEmpty {
                    line("\(losing.count) of \(summary.stores.count) stores lost money last month",
                         losing.prefix(4).map { $0.name }.joined(separator: ", ") + (losing.count > 4 ? "…" : ""),
                         icon: .warning, tint: MB.loss, action: onLosing)
                }
                if let firstUnmanaged = unmanaged.first {
                    line("\(unmanaged.count) \(unmanaged.count == 1 ? "store has" : "stores have") no store manager",
                         "You run \(unmanaged.count == 1 ? "it" : "them") yourself. Hire one in the store's Team, or let a chain manager fill them.",
                         icon: .person, tint: MB.caution) { store.openCompany(firstUnmanaged.id, section: .staff) }
                }
                if boardItems > 0 {
                    line("The board has \(boardItems) \(boardItems == 1 ? "item" : "items") to decide", "Approve or decline at the board.",
                         icon: .boardTable, tint: MB.brass, action: onBoard)
                }
                if applicants > 0, let franchisingID = summary.franchisingCompanyID {
                    line("\(applicants) franchise \(applicants == 1 ? "applicant is" : "applicants are") waiting", "Talk to them under Growth, Franchising.",
                         icon: .personPlus, tint: MB.gain) { store.push(.franchising(franchisingID)) }
                }
            }
            .padding(MB.Space.l)
            .mbCard()
        }
    }

    private func line(_ title: String, _ sub: String, icon: MBIcon, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            MBRow(title: title, subtitle: sub, chevron: true) {
                MBIconView(icon, size: 20, color: tint).frame(width: 36, height: 36).mbWell()
            }
        }
        .buttonStyle(MBRowButtonStyle())
    }
}

struct LocationsSummary: ScreenSummary {
    struct Runner: Equatable, Sendable {
        var name: String?
        var role: String?
        var face: String?
        var health: StructureNode.Health?
        var action: StructureNode.Action
        var isBranch: Bool
    }

    var runners: [Int: Runner]
    var chainHealth: StructureNode.Health?

    static func make(_ e: GameEngine, chainID: Int) -> LocationsSummary {
        guard let sum = e.chainSummary(id: chainID) else { return LocationsSummary(runners: [:], chainHealth: nil) }
        var byID: [String: StructureNode] = [:]
        for n in e.structureTree() { byID[n.id] = n }
        var runners: [Int: Runner] = [:]
        for s in sum.stores {
            let node = byID["loc:\(s.id)"]
            let person: Person? = node?.runnerPersonID.flatMap { e.state.people[$0] }
            runners[s.id] = Runner(name: node?.runnerName ?? s.managerName, role: person?.role, face: person?.faceKey,
                                   health: node?.health, action: node?.primaryAction ?? .open, isBranch: e.isBranch(companyID: s.id))
        }
        return LocationsSummary(runners: runners, chainHealth: byID["chain:\(chainID)"]?.health)
    }
}

struct ChainStoreComparison: View {
    enum Sort: String, CaseIterable, Hashable { case profit = "Profit", revenue = "Revenue", city = "City", name = "Name" }
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var summary: Chains.Summary
    var currency: Currency
    @Binding var sort: Sort
    @Binding var pending: PendingAction?
    @State private var query = ""
    @State private var openRulesFor: Int?
    @State private var flashed: Set<Int> = []
    @State private var lastRanks: [Int: Int] = [:]
    @Namespace private var ns

    static func rowID(_ id: Int) -> String { "chain-store-\(id)" }

    private var locations: LocationsSummary? { store.summary("locations.\(summary.id)") { e in LocationsSummary.make(e, chainID: summary.id) } }

    var body: some View {
        let all = sorted(summary.stores.filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) || $0.cityName.localizedCaseInsensitiveContains(query) })
        let ranks: [Int: Int] = Dictionary(uniqueKeysWithValues: all.enumerated().map { ($0.element.id, $0.offset + 1) })
        LazyVStack(alignment: .leading, spacing: MB.Space.m) {
            HStack {
                Text("Locations").mbText(.cardTitle, color: MB.ink)
                Spacer()
                Text("\(summary.stores.count)").mbText(.caption, color: MB.inkFaint)
            }
            if summary.stores.count > 1 {
                MBSegmented(selection: $sort, items: Sort.allCases, title: { $0.rawValue }, style: .range, label: "Sort locations")
            }
            if summary.stores.count > 12 {
                MBField(text: $query, placeholder: "Search locations or cities")
            }
            if all.isEmpty { MBEmptyState.nothingFound(title: "No location matches.") }
            if sort == .city {
                let cities = Array(Set(all.map { $0.cityName })).sorted()
                ForEach(cities, id: \.self) { city in
                    let list = all.filter { $0.cityName == city }
                    HStack {
                        Text(city).mbText(.caption, color: MB.inkSoft)
                        Spacer()
                        Text("\(list.count) · \(currency.tidyShort(list.reduce(0) { $0 + $1.profit })) / mo").mbText(.caption, color: MB.inkFaint).monospacedDigit()
                    }
                    .padding(.top, MB.Space.s)
                    ForEach(list) { s in row(s, rank: ranks[s.id] ?? 0) }
                }
            } else {
                ForEach(all) { (s: Chains.StoreLine) in row(s, rank: ranks[s.id] ?? 0) }
            }
        }
        .animation(MBMotion.enter, value: sort)
        .onChange(of: ranks) { old, new in flash(old, new) }
    }

    private func flash(_ old: [Int: Int], _ new: [Int: Int]) {
        let changed = Set(new.filter { old[$0.key] != nil && old[$0.key] != $0.value }.map(\.key))
        guard !changed.isEmpty else { return }
        flashed = changed
        withAnimation(MBMotion.flashOut) { flashed = [] }
    }

    private func askClose(_ id: Int) {
        guard let p = engine.branchClosurePlan(storeID: id) else { store.show("This store cannot be closed as a branch.", tone: "warn"); return }
        var lines: [String] = ["Stock and equipment go to \(p.receiverName)."]
        if !p.transfers.isEmpty { lines.append("\(p.transfers.count.peopleText) move to other stores.") }
        if p.redundancies > 0 { lines.append("\(p.redundancies.peopleText) made redundant (\(currency.tidyShort(p.redundancyPay))).") }
        lines.append(p.net >= 0 ? "The chain gets about \(currency.tidyShort(p.net))." : "It costs the chain about \(currency.tidyShort(-p.net)).")
        pending = PendingAction(title: "Close \(p.storeName)?", message: lines.joined(separator: " "), button: "close the branch", destructive: true) {
            switch store.act({ $0.closeBranch(storeID: id) }) {
            case .success(let done)?:
                MBHaptics.play(.sealThud)
                store.show("\(done.storeName) is closed. Its people and stock went to \(done.receiverName).", tone: "good")
            case .failure(.votedDown(let pct))?:
                MBHaptics.play(.outcomeBad)
                store.show("The co-owners voted it down: \(pct)% of the shares were for it. \(p.storeName) stays open.", tone: "warn")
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
            case .success(let done)?:
                MBHaptics.play(.sealThud)
                store.show("\(done.storeName) is sold for \(currency.tidyShort(done.price)).", tone: "good")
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

    private func row(_ s: Chains.StoreLine, rank: Int) -> some View {
        let runner = locations?.runners[s.id]
        let isHead: Bool = summary.stores.first?.id == s.id
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                Text("\(rank)").mbText(.micro, color: MB.brassHi).monospacedDigit()
                    .padding(.horizontal, MB.Space.xs)
                    .background(Capsule().fill(MB.brassHi.opacity(flashed.contains(s.id) ? 1 : 0)))
                Spacer(minLength: 0)
            }
            ChainLocationCard(line: s, place: ChainWords.place(s, brand: summary.name), tradeID: summary.tradeID, isHead: isHead,
                              health: runner?.health, action: runner?.action ?? .open,
                              runnerName: runner?.name, runnerRole: runner?.role, runnerFace: runner?.face,
                              currency: currency, canLeave: runner?.isBranch ?? false, rulesOpen: openRulesFor == s.id,
                              onRules: { withAnimation(MBMotion.enter) { openRulesFor = openRulesFor == s.id ? nil : s.id } },
                              onSell: { askSell(s.id) }, onClose: { askClose(s.id) })
            if openRulesFor == s.id {
                StoreRules(engine: engine, storeID: s.id)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(MB.Space.l)
        .mbCard(lift: .flat)
        .matchedGeometryEffect(id: s.id, in: ns)
        .transition(.opacity.combined(with: .scale(scale: 0.96)))
        .id(Self.rowID(s.id))
    }
}

struct ChainRulesScreen: View {
    @Environment(GameStore.self) var store
    @Environment(\.dismiss) private var dismiss
    var chainID: Int
    @State private var rippleCount = 0

    var body: some View {
        if let e = store.engine, let sum = e.chainSummary(id: chainID) {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: MB.Space.l) {
                    ChainNetworkCard(chainID: chainID, ripple: rippleCount, compact: true)
                    ChainRulesSection(engine: e, chainID: chainID, onRuleChanged: { rippleCount += 1 })
                }
                .padding(.horizontal, MB.Space.page).padding(.bottom, MB.Space.xl)
            }
            .scrollIndicators(.hidden)
            .mbScreen(title: "Chain rules", subtitle: sum.name, showsBack: true)
        } else {
            MBScroll {
                MBEmptyState(drawing: .emptyNetwork, title: "This chain no longer exists.", actionTitle: "Back to Group", action: { dismiss() })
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
    var onRuleChanged: () -> Void = {}
    @State private var pending: PendingAction?
    @State private var flow: JVCallFlow?

    private var rules: JSONValue { engine.chainRules(chainID: chainID) }
    private var board: Company? { engine.jvBoardCompany(chainID: chainID) }

    private func propose(_ rule: String, number: Double = 0, text: String = "", label: String) -> Bool {
        guard let b = board else { return false }
        flow = JVCallFlow(store: store, proposal: BoardProposal(companyID: b.id, boardName: b.name, change: .setting(JointVenture.Setting(chainID: chainID, rule: rule, number: number, text: text, label: label)),
                                                                 title: label, effect: "If it passes it holds for every store in the group."))
        return true
    }

    private func apply(_ rule: Chains.Rule, _ label: String) {
        if store.settle(store.act { $0.setChainRule(chainID: chainID, rule: rule) }, label + ".") { onRuleChanged() }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            if let b = board {
                Text("\(b.name) has co-owners, so a rule change is a proposal the owners vote on.").mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            rule("Prices") { priceRule }
            rule("Ordering") { orderingRule }
            rule("Pay") { payRule }
            rule("Marketing") { marketingRule }
            knobRules
        }
        .padding(MB.Space.l)
        .mbCard()
        .mbConfirm($pending)
        .fullScreenCover(item: $flow) { (f: JVCallFlow) in JVCallTalkView(flow: f) }
    }

    private func rule<C: View>(_ title: String, @ViewBuilder _ control: () -> C) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(title).mbText(.cardTitle, color: MB.ink)
            control()
        }
    }

    private var priceRule: some View {
        let levels: [Double] = [-1.0, 0.0, 1.0]
        let names: [String] = ["Cheaper", "Market price", "Premium"]
        let now: Double = rules["price"].double
        let nearest: Double = levels.min(by: { abs($0 - now) < abs($1 - now) }) ?? 0
        let binding = Binding<Double>(get: { nearest }, set: { (v: Double) in
            let label: String = "Chain price rule: \(names[levels.firstIndex(of: v) ?? 1].lowercased())"
            if propose("price", number: v, label: label) { return }
            apply(.price(v), label)
        })
        return MBSegmented(selection: binding, items: levels, title: { names[levels.firstIndex(of: $0) ?? 1] }, style: .tabs, label: "Prices")
    }

    private var orderingRule: some View {
        let names: [String] = ["Lean", "Balanced", "Generous"]
        let binding = Binding<Int>(get: { rules["stockPol"].int }, set: { (v: Int) in
            let label: String = "Chain ordering rule: \(names[min(2, max(0, v))].lowercased())"
            if propose("stock", number: Double(v), label: label) { return }
            apply(.stockPolicy(v), label)
        })
        return MBSegmented(selection: binding, items: [0, 1, 2], title: { names[$0] }, style: .tabs, label: "Ordering")
    }

    private var payRule: some View {
        let steps: [Double] = [0.0, 0.05]
        let labels: [String] = ["Market pay", "5% above market"]
        let nearest: Double = rules["pay"].double >= 0.025 ? 0.05 : 0.0
        let binding = Binding<Double>(get: { nearest }, set: { (v: Double) in
            let label: String = v == 0 ? "Chain pay rule: market pay" : "Chain pay rule: 5% above market"
            if propose("pay", number: v, label: label) { return }
            apply(.pay(v), label)
        })
        return MBSegmented(selection: binding, items: steps, title: { labels[steps.firstIndex(of: $0) ?? 0] }, style: .tabs, label: "Pay")
    }

    private var marketingRule: some View {
        let labels: [String: String] = ["own": "Each store", "normal": "Chain-wide", "heavy": "Heavy"]
        let raw: String = rules["mkt"].string
        let shown: String = (raw.isEmpty || raw == "own") ? "own" : (raw == "heavy" ? "heavy" : "normal")
        let binding = Binding<String>(get: { shown }, set: { (v: String) in
            let label: String = v == "own" ? "Each store runs its own marketing" : "Chain marketing rule: \((labels[v] ?? v).lowercased())"
            if propose("marketing", text: v, label: label) { return }
            apply(.marketing(v), label)
        })
        return MBSegmented(selection: binding, items: ["own", "normal", "heavy"], title: { labels[$0] ?? $0 }, style: .tabs, label: "Marketing")
    }

    @ViewBuilder private var knobRules: some View {
        if let trade = engine.chainTrade(chainID: chainID) {
            ForEach(trade.knobs, id: \.id) { knob in knobStandard(knob, rules["knob"][knob.id]) }
        }
    }

    private func knobStandard(_ knob: Knob, _ current: JSONValue) -> some View {
        let cur = engine.homeCurrency
        let exceptions = engine.chainKnobExceptions(chainID: chainID, knob: knob.id)
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(knob.name).mbText(.cardTitle, color: MB.ink)
            ScrollView(.horizontal) {
                HStack(spacing: MB.Space.s) {
                    MBChip(title: "Each store decides", isSelected: current.isNull) {
                        if current.isNull { return }
                        if propose("knobFree", text: knob.id, label: "\(knob.name) is each store's choice") { return }
                        pending = PendingAction(title: "Leave \(knob.name) to each store?", message: "Stores keep what they sell by now and can change it themselves, each paying its own changeover.", button: "Leave to stores") {
                            if store.settle(store.act { $0.releaseChainKnob(chainID: chainID, knob: knob.id) }, "\(knob.name) is now each store's choice.", same: "\(knob.name) was already each store's choice.", tone: "good") { onRuleChanged() }
                        }
                    }
                    ForEach(Array(knob.options.enumerated()), id: \.offset) { i, o in
                        if knob.isMulti {
                            let on = !current.isNull && current.int & (1 << i) != 0
                            MBChip(title: o.name, isSelected: on) { askStandard(knob, Knobs.mask(current.isNull ? 0 : current.int, option: i, on: !on), cur) }
                        } else {
                            MBChip(title: o.name, isSelected: !current.isNull && current.int == i) { askStandard(knob, i, cur) }
                        }
                    }
                }
            }
            .scrollIndicators(.hidden)
            if !exceptions.isEmpty {
                let names: String = exceptions.map { ex in ex.storeName + " (" + optionNames(knob, ex.value) + ")" }.joined(separator: "; ")
                HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                    MBIconView(.lock, size: 12, color: MB.caution)
                    Text("\(exceptions.count) store\(exceptions.count == 1 ? "" : "s") could not follow yet and keep what they have: " + names + ".")
                        .mbText(.caption, color: MB.caution).fixedSize(horizontal: false, vertical: true)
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
                onRuleChanged()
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
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("Add your other \((engine.data.catalog[summary.tradeID]?.name ?? "").lowercased()) companies").mbText(.cardTitle, color: MB.ink)
                ForEach(join, id: \.id) { (c: Company) in
                    MBRow(title: c.name, subtitle: engine.cityName(c)) {
                        MBCrestWell(art: EmpireArt.trade(c.type), size: .s44, label: c.name)
                    } trailing: {
                        HStack(spacing: MB.Space.xs) {
                            Button("Add") { add(c, rename: false) }.buttonStyle(MBSecondaryButtonStyle(size: .small))
                            Button("Add and rename") { add(c, rename: true) }.buttonStyle(MBQuietButtonStyle())
                        }
                    }
                }
            }
            .padding(MB.Space.l)
            .mbCard()
        }
    }

    private func add(_ c: Company, rename: Bool) {
        store.act { $0.joinChain(chainID: summary.id, companyID: c.id, rename: rename) }
        if store.engine?.chainSummary(containing: c.id)?.id == summary.id {
            MBHaptics.play(.stamp)
            store.show("\(c.name) is now a store of \(summary.name).", tone: "good")
        } else {
            MBHaptics.play(.refuse)
            store.show("\(c.name) could not join the chain.", tone: "warn")
        }
    }
}
