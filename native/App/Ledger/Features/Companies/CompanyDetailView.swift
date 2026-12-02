import SwiftUI
import GameCore
import Countries
import Finance
import Businesses
import Simulation

enum CompanySection: String, CaseIterable, Hashable {
    case overview = "Overview", projects = "Projects", staff = "Team", finances = "Stats", operations = "Manage"
    case salesMarket = "Sales"
    case marketing = "Marketing", customers = "Customers", market = "Market", setup = "Setup"
    case properties = "Properties", book = "Book"
    case energy = "Plant", salmon = "Fish", club = "Club"
    case chain = "Chain"
}

extension CompanySection {
    init?(key: String) {
        guard let s = CompanySection.allCases.first(where: { "\($0)" == key }) else { return nil }
        self = s
    }

    var shortTitle: String { rawValue }
}

enum CompanyTab: String, CaseIterable, Hashable {
    case overview = "Overview", team = "Team", manage = "Manage", sales = "Sales", stats = "Stats"
    var id: String { rawValue.lowercased() }
}

enum StatsPart: String, CaseIterable, Hashable { case finances = "Finances", customers = "Customers" }

enum SalesPart: String, CaseIterable, Hashable { case sales = "Sales", projects = "Projects" }

enum OverviewPage: String, Hashable, Identifiable {
    case sales = "Sales", run = "Run the place", stats = "Money and stats", customers = "Customers", projects = "Projects"
    var id: String { rawValue }
}

struct CompanyDetailView: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    var part: String? = nil
    @State private var segment: CompanyTab
    @State private var statsPart: StatsPart = .finances
    @State private var salesPart: SalesPart = .sales
    @State private var moneyPart: CompanyMoneyPart = .summary
    @State private var appliedPart = false
    @State private var heroScrolledAway = false
    @State private var forward = true
    @State private var peers: GroupPeers?
    @State private var switcherOpen = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.mbMotion) private var motion

    init(companyID: Int, initial: CompanyTab? = nil, part: String? = nil) {
        self.companyID = companyID
        self.part = part
        _segment = State(initialValue: initial ?? .overview)
    }

    var body: some View {
        if let e = store.engine {
            let summary: CompanyPageSummary = store.summary("company.\(companyID)") { (engine: GameEngine) -> CompanyPageSummary in
                CompanyPageSummary.make(engine, companyID: companyID)
            } ?? CompanyPageSummary.make(e, companyID: companyID)
            if !summary.exists {
                MBEmptyState(drawing: .emptyCompanyGone, title: "This company no longer exists.", actionTitle: "Back", action: { dismiss() })
                    .frame(maxWidth: .infinity, minHeight: 360)
                    .padding(.top, MB.Space.xxl)
                    .accessibilityIdentifier("empty-companyGone")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .mbScreen(title: "")
            } else if summary.isSetup, let co = e.state.company(companyID) {
                ScrollView {
                    CompanySetupScreen(engine: e, company: co)
                        .padding(.horizontal, MB.Space.page).padding(.top, MB.Space.xs).padding(.bottom, MB.Space.l)
                        .frame(maxWidth: 560).frame(maxWidth: .infinity)
                }
                .scrollIndicators(.hidden)
                .mbScreen(title: "Setup", subtitle: co.name) { MBStatusPill(text: "Setting up", state: .live) }
            } else if let co = e.state.company(companyID) {
                page(summary, co, e)
            }
        } else {
            MBScroll {
                MBSkeletonCard(kind: .hero)
                MBSkeletonCard(kind: .half)
                MBSkeletonCard(kind: .half)
            }
            .mbScreen(title: "")
        }
    }

    private func page(_ summary: CompanyPageSummary, _ co: Company, _ e: GameEngine) -> some View {
        let tabs: [CompanyTab] = summary.tabs
        let current: CompanyTab = tabs.contains(segment) ? segment : .overview
        return ScrollViewReader { (proxy: ScrollViewProxy) in
            ScrollView {
                LazyVStack(spacing: MB.Space.gutter, pinnedViews: [.sectionHeaders]) {
                    MBTradeHero(summary: summary.hero)
                        .id("hero")
                        .coachTopStrip(.companyPage, height: 150)
                    Section {
                        Group { content(current, co, e, summary) }
                            .id(current)
                            .transition(.asymmetric(
                                insertion: .opacity.combined(with: .offset(x: motion.reduceMotion ? 0 : (forward ? 12 : -12))),
                                removal: .opacity))
                            .animation(MBMotion.enter, value: current)
                    } header: {
                        tabStrip(tabs, current).id("tabs")
                    }
                }
                .padding(.horizontal, MB.Space.page)
                .padding(.top, MB.Space.m)
                .padding(.bottom, MB.Space.xl)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
            .onScrollGeometryChange(for: Bool.self) { (g: ScrollGeometry) -> Bool in g.contentOffset.y > 170 } action: { (_: Bool, now: Bool) in
                heroScrolledAway = now
            }
            .onChange(of: segment) { (_: CompanyTab, _: CompanyTab) in
                guard heroScrolledAway else { return }
                var t = Transaction()
                t.disablesAnimations = true
                withTransaction(t) { proxy.scrollTo("tabs", anchor: .top) }
            }
        }
        .mbScreen(title: summary.title, subtitle: "", showsBack: true, titleVisible: heroScrolledAway) {
            HStack(spacing: MB.Space.s) {
                if e.state.companies.count > 1 { switcherButton(e) }
                CompanyCustomiseButton(companyID: companyID)
            }
        }
        .mbSheet(isPresented: $switcherOpen, title: "Your companies", detent: .fit) {
            if let peers { switcherSheet(peers, e) }
        }
        .onAppear { applyPart(tabs); openSalesForGuide(tabs) }
    }

    private func tabStrip(_ tabs: [CompanyTab], _ current: CompanyTab) -> some View {
        let binding: Binding<CompanyTab> = Binding(get: { current }, set: { (t: CompanyTab) in change(to: t, in: tabs) })
        return MBSegmented(selection: binding, items: tabs, title: { (t: CompanyTab) -> String in t.rawValue }, style: .tabs,
                           label: "Company sections", identifier: { (t: CompanyTab) -> String in "company-tab-\(t.id)" })
            .coachAnchor(.companyTabs)
            .padding(.vertical, MB.Space.s)
            .frame(maxWidth: .infinity)
            .background(MB.ground)
    }

    private func change(to t: CompanyTab, in tabs: [CompanyTab]) {
        let old: Int = tabs.firstIndex(of: segment) ?? 0
        let new: Int = tabs.firstIndex(of: t) ?? 0
        forward = new > old
        segment = t
    }

    private func switcherButton(_ e: GameEngine) -> some View {
        MBRoundButton(icon: .group, label: "Switch company") {
            peers = GroupPeers.make(store, e, companyID: companyID)
            switcherOpen = true
        }
    }

    private func switcherSheet(_ peers: GroupPeers, _ e: GameEngine) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            if let g = peers.entity {
                Button {
                    switcherOpen = false
                    store.push(.entity(g.id, .overview))
                } label: {
                    MBRow(title: "\(g.name) in Group", chevron: true, leading: {
                        MBIconView(.group, size: MB.Icon.m, color: MB.brass)
                    }, trailing: { EmptyView() })
                }
                .buttonStyle(MBPressStyle())
                .accessibilityIdentifier("company-open-group")
            }
            if let family = peers.family, peers.familyIDs.count > 1 {
                Text(family.isChain ? "Stores of \(family.name)" : family.name).mbText(.caption, color: MB.inkSoft)
                ForEach(peers.familyIDs.filter { (x: Int) -> Bool in x != companyID }, id: \.self) { (id: Int) in companyRow(id, e) }
            }
            if !peers.otherIDs.isEmpty {
                Text(peers.family == nil ? "Your companies" : "Other companies").mbText(.caption, color: MB.inkSoft)
                ForEach(peers.otherIDs, id: \.self) { (id: Int) in companyRow(id, e) }
            }
        }
        .padding(.horizontal, MB.Space.page)
    }

    @ViewBuilder private func companyRow(_ id: Int, _ e: GameEngine) -> some View {
        if let co = e.state.company(id) {
            Button {
                switcherOpen = false
                store.replaceTop(with: route.with(company: id))
            } label: {
                MBRow(title: co.name, subtitle: e.cityName(co), leading: {
                    MBCrestWell(art: TradeArt.crest(logoID: e.companyLogoID(companyID: id), tradeID: co.type), size: .s44, label: co.name)
                        .scaleEffect(0.9)
                }, trailing: { EmptyView() })
            }
            .buttonStyle(MBPressStyle())
            .accessibilityIdentifier("company-switch-\(id)")
        }
    }

    private var route: NavRoute { .company(companyID) }

    private func openOps(_ p: OpsPart) { store.push(.ops(companyID, p.rawValue)) }

    @ViewBuilder private func content(_ tab: CompanyTab, _ co: Company, _ e: GameEngine, _ summary: CompanyPageSummary) -> some View {
        let a: [CompanySection] = Self.availableSections(co, e)
        VStack(alignment: .leading, spacing: MB.Space.gutter) {
            switch tab {
            case .overview:
                CompanyOverview(engine: e, company: co,
                                openPage: { (p: OverviewPage) in openPage(p, co, e) },
                                openTab: { (t: CompanyTab) in withAnimation(MBMotion.enter) { change(to: t, in: summary.tabs) } },
                                openOps: { (p: OpsPart) in openOps(p) },
                                openMoney: { (m: CompanyMoneyPart) in
                                    moneyPart = m
                                    statsPart = .finances
                                    withAnimation(MBMotion.enter) { change(to: .stats, in: summary.tabs) }
                                })
                if JointVenturePartnersCard.applies(co, e) {
                    if store.levelOpen(.jointVentures) { JointVenturePartnersCard(engine: e, company: co) } else { LevelLockCard(feature: .jointVentures) }
                }
                if CompanySoftwareSection.applies(co, e) { CompanySoftwareSection(engine: e, company: co).id(co.id) }
            case .team:
                CompanyTeam(engine: e, company: co)
            case .manage:
                if a.contains(.operations) {
                    CompanyOperations(engine: e, company: co, part: Binding<OpsPart>(get: { OpsPart.supply }, set: { (p: OpsPart) in openOps(p) }))
                } else {
                    CompanyClub(engine: e, company: co)
                }
                CompanyCloseButton(engine: e, company: co)
            case .sales:
                salesContent(co, e, summary)
            case .stats:
                MBSegmented(selection: $statsPart, items: StatsPart.allCases, title: { (p: StatsPart) -> String in p.rawValue }, style: .tabs,
                            label: "Stats sections", identifier: { (p: StatsPart) -> String in "stats-part-\(p.rawValue.lowercased())" })
                switch statsPart {
                case .finances:
                    CompanyMoney(engine: e, company: co, part: $moneyPart)
                    CompanyMorePages(engine: e, company: co, pages: [.book])
                case .customers:
                    CompanyCustomers(engine: e, company: co)
                }
            }
        }
    }

    private func openPage(_ p: OverviewPage, _ co: Company, _ e: GameEngine) {
        switch p {
        case .sales: salesPart = .sales; show(.sales)
        case .run: show(.manage)
        case .stats: statsPart = .finances; show(.stats)
        case .customers: statsPart = .customers; show(.stats)
        case .projects: salesPart = .projects; show(.sales)
        }
    }

    private func show(_ t: CompanyTab) {
        guard let e = store.engine, let co = e.state.company(companyID) else { return }
        withAnimation(MBMotion.enter) { change(to: t, in: Self.tabs(co, e)) }
    }

    @ViewBuilder private func salesContent(_ co: Company, _ e: GameEngine, _ summary: CompanyPageSummary) -> some View {
        if summary.hasProjects {
            MBSegmented(selection: $salesPart, items: SalesPart.allCases, title: { (p: SalesPart) -> String in p.rawValue }, style: .tabs,
                        label: "Sales sections", identifier: { (p: SalesPart) -> String in "sales-part-" + p.rawValue.lowercased() })
            if salesPart == .projects {
                CompanyProjectsPage(engine: e, company: co)
            } else {
                CompanySales(engine: e, company: co)
            }
        } else {
            CompanySales(engine: e, company: co)
        }
    }

    /// While the guide waits for a product and its price, the company opens on Sales where both are.
    private func openSalesForGuide(_ tabs: [CompanyTab]) {
        guard part == nil, tabs.contains(.sales), store.tutorialStep == .openCompany || store.tutorialStep == .setPrice else { return }
        segment = .sales
    }

    private func applyPart(_ tabs: [CompanyTab]) {
        guard !appliedPart else { return }
        appliedPart = true
        guard let part else { return }
        if let t = CompanyTab(rawValue: part), tabs.contains(t) { segment = t; return }
        if let p = OverviewPage(rawValue: part) {
            if p == .customers { statsPart = .customers } else if p == .projects { salesPart = .projects }
            return
        }
        if let m = CompanyMoneyPart(rawValue: part) { moneyPart = m }
        if let sp = StatsPart(rawValue: part) { statsPart = sp }
    }

    static func tabs(_ co: Company, _ e: GameEngine) -> [CompanyTab] {
        let a = availableSections(co, e)
        var out: [CompanyTab] = [.overview]
        if a.contains(.staff) { out.append(.team) }
        if a.contains(.operations) || a.contains(.club) { out.append(.manage) }
        if a.contains(.operations) { out.append(.sales) }
        out.append(.stats)
        return out
    }

    static func isLeaf(_ s: CompanySection) -> Bool {
        switch s {
        case .market, .setup, .book, .energy, .salmon, .club, .chain: return true
        default: return false
        }
    }

    static func tab(for section: CompanySection, _ co: Company, _ e: GameEngine) -> CompanyTab? {
        let a = availableSections(co, e)
        switch section {
        case .overview: return .overview
        case .staff: return a.contains(.staff) ? .team : .overview
        case .operations, .properties: return (a.contains(.operations) || a.contains(.club)) ? .manage : .overview
        case .club: return a.contains(.operations) ? nil : (a.contains(.club) ? .manage : .overview)
        case .salesMarket, .projects, .marketing: return a.contains(.operations) ? .sales : .overview
        case .finances, .customers: return .stats
        default: return nil
        }
    }

    static func landing(_ section: CompanySection) -> String? {
        switch section {
        case .customers: return OverviewPage.customers.rawValue
        case .finances: return OverviewPage.stats.rawValue
        case .operations: return OverviewPage.run.rawValue
        case .marketing: return OverviewPage.sales.rawValue
        case .projects: return OverviewPage.projects.rawValue
        default: return nil
        }
    }

    static func hasProjects(_ co: Company, _ e: GameEngine) -> Bool {
        availableSections(co, e).contains(.projects)
    }

    static func availableSections(_ co: Company, _ e: GameEngine) -> [CompanySection] {
        let family = e.tradeInfo(companyID: co.id)?.family
        var own: [CompanySection] = family == "rent" ? [.properties] : family == "fin" ? [.book] : family == "project" ? [.projects] : []
        switch co.type {
        case "power", "oilgas": own = [.energy]
        case "salmon": own = [.salmon]
        case "club": own = [.club]
        default: break
        }
        if co.status == .setup { return own + [.setup, .overview, .finances] }
        if co.type == "club" { return [.overview] + own + [.finances] }
        let extra: Set<CompanySection> = [.projects, .properties, .book, .energy, .salmon, .club, .chain, .salesMarket]
        var list = CompanySection.allCases.filter { $0 != .setup && !extra.contains($0) }
        if !own.isEmpty { list.insert(contentsOf: own, at: 1) }
        return list
    }
}

@MainActor
struct GroupPeers {
    var entity: GroupEntity?
    var family: GroupEntity?
    var familyIDs: [Int]
    var otherIDs: [Int]

    static func make(_ store: GameStore, _ e: GameEngine, companyID: Int) -> GroupPeers {
        let list: [GroupEntity] = GroupEntities.cached(store) ?? GroupEntities.build(e)
        let family: GroupEntity? = list.first(where: { (g: GroupEntity) -> Bool in g.isChain && g.members.contains(companyID) })
        let familyIDs: [Int] = (family?.members ?? []).filter { (id: Int) -> Bool in e.state.company(id) != nil }
        var others: [Int] = []
        for g in list {
            let ids: [Int] = g.isChain ? g.members : [g.companyID]
            for id in ids where id != companyID && !familyIDs.contains(id) && !others.contains(id) && e.state.company(id) != nil {
                others.append(id)
            }
        }
        return GroupPeers(entity: GroupEntities.find(list, companyID: companyID), family: family, familyIDs: familyIDs, otherIDs: others)
    }

    func context(companyID: Int) -> String {
        if let family, let i = familyIDs.firstIndex(of: companyID) {
            return "\(family.name) \u{00B7} \(family.isChain ? "store " : "")\(i + 1) of \(familyIDs.count)"
        }
        let n: Int = otherIDs.count + 1
        return n > 1 ? "Your group \u{00B7} \(n) companies" : "Your group"
    }
}
