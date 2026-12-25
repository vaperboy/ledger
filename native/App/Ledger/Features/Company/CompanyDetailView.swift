import SwiftUI
import GameCore
import Countries
import Finance
import Businesses
import Simulation

enum CompanySection: String, CaseIterable, Hashable {
    case overview = "Overview", projects = "Work", staff = "Team", results = "Results", operations = "Manage"
    case salesMarket = "Sales"
    case marketing = "Marketing", customers = "Customers", market = "Market", setup = "Setup"
    case properties = "Properties"
    case energy = "Plant", salmon = "Fish", club = "Club"
    case growth = "Growth"
    case suppliers = "Suppliers"
    case software = "Software"
}

extension CompanySection {
    init?(key: String) {
        guard let s = CompanySection.allCases.first(where: { "\($0)" == key }) else { return nil }
        self = s
    }
}

enum CompanyTab: String, CaseIterable, Hashable {
    case dashboard = "Dashboard", team = "Team", manage = "Manage", sales = "Sales", results = "Results"
    var id: String { rawValue.lowercased() }
}

enum SalesPart: String, CaseIterable, Hashable { case sales, work, customers }

struct CompanyStop: Equatable {
    var tab: CompanyTab
    var part: SalesPart = .sales
    var offset: CGFloat = 0
}

struct CompanyBackSteps: Equatable {
    private(set) var stops: [CompanyStop] = []

    var canStepBack: Bool { !stops.isEmpty }

    mutating func move(from: CompanyStop, to: CompanyTab) {
        guard to == .team || to == .sales else {
            stops = []
            return
        }
        if from.tab != .team && from.tab != .sales { stops.append(from) }
    }

    mutating func jump(from: CompanyStop) { stops.append(from) }

    mutating func back() -> CompanyStop? { stops.popLast() }

    var fromTheTop: CompanyBackSteps {
        var copy = self
        copy.stops = stops.map { (s: CompanyStop) -> CompanyStop in CompanyStop(tab: s.tab, part: s.part) }
        return copy
    }
}

private final class CompanyScrollMark {
    var offset: CGFloat = 0
}

enum CompanyLanding: String, Hashable, Identifiable {
    case sales = "Sales", run = "Run the place", results = "Results", customers = "Customers", work = "Work"
    var id: String { rawValue }
}

struct CompanyDetailView: View {
    private static let titleDepth: CGFloat = 120
    private static let pictureAir: CGFloat = 128
    private static let manageAir: CGFloat = 24

    @Environment(GameStore.self) var store
    @Environment(\.mbTabActive) private var tabActive
    var companyID: Int
    var part: String? = nil
    @State private var segment: CompanyTab
    @State private var salesPart: SalesPart = .sales
    @State private var appliedPart = false
    @State private var peers: GroupPeers?
    @State private var switcherOpen = false
    @State private var growthOpen = false
    @State private var scrolled = false
    @State private var titleGone = false
    @State private var backSteps = CompanyBackSteps()
    @State private var position = ScrollPosition(edge: .top)
    @State private var mark = CompanyScrollMark()
    @Environment(\.dismiss) private var dismiss
    @Environment(\.mbBack) private var back
    @Environment(\.mbHidesBack) private var hidesBack
    @Environment(\.mbTrail) private var trail
    @Environment(\.mbPhoneHome) private var phoneHome
    @Environment(\.dynamicTypeSize) private var type

    init(companyID: Int, initial: CompanyTab? = nil, part: String? = nil) {
        self.companyID = companyID
        self.part = part
        _segment = State(initialValue: initial ?? .dashboard)
    }

    var body: some View {
        if let e = store.engine {
            let id: Int = companyID
            let summary: CompanyPageSummary = store.refreshedSummary("company.\(id)", live: tabActive) { (engine: GameEngine) -> CompanyPageSummary in
                CompanyPageSummary.make(engine, companyID: id)
            } ?? CompanyPageSummary.make(e, companyID: id)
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
                .mbScreen(title: "Getting ready", subtitle: co.name) { MBStatusPill(text: "Setting up", state: .live) }
                .modifier(CompanyColours(companyID: companyID))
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

    private func face(_ summary: CompanyPageSummary, _ co: Company, _ e: GameEngine) -> CompanyFace {
        let identity: CompanyIdentity = summary.header.identity
        let style = e.companyStyle(companyID: co.id)
        let detail: String = [identity.trade, identity.city].filter { (t: String) -> Bool in !t.isEmpty }.joined(separator: " in ")
        return CompanyFace(name: co.name, detail: detail, tradeID: co.type, logoID: e.companyLogoID(companyID: co.id), hue: style.theme,
                           mark: style.badge, backdropID: e.companyBackdrop(companyID: co.id), rating: "", funder: FunderShared.shared.mine?.tier?.rawValue ?? "")
    }

    private func page(_ summary: CompanyPageSummary, _ co: Company, _ e: GameEngine) -> some View {
        let tabs: [CompanyTab] = summary.tabs
        let current: CompanyTab = Self.shown(segment, in: tabs)
        let look: CompanyFace = face(summary, co, e)
        let palette: CompanyPalette = CompanyPalette.of(hue: look.hue, tradeID: look.tradeID)
        let air: CGFloat = headingAir(current)
        return ScrollView {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                if current != .team { heading(look, summary, air) }
                bar(tabs, current)
                VStack(alignment: .leading, spacing: MB.Space.gutter) {
                    content(current, co, e, summary)
                }
                .mbSectionSlide(current, in: tabs, spacing: MB.Space.gutter)
            }
            .padding(.horizontal, MB.Space.page)
            .padding(.bottom, MB.Space.xl)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .scrollPosition($position)
        .onScrollGeometryChange(for: CGFloat.self) { (g: ScrollGeometry) -> CGFloat in g.contentOffset.y + g.contentInsets.top } action: { (_: CGFloat, y: CGFloat) in mark.offset = y }
        .onScrollGeometryChange(for: Bool.self) { (g: ScrollGeometry) -> Bool in g.contentOffset.y + g.contentInsets.top > 4 } action: { (_: Bool, now: Bool) in scrolled = now }
        .onScrollGeometryChange(for: Bool.self) { (g: ScrollGeometry) -> Bool in g.contentOffset.y + g.contentInsets.top > Self.titleDepth + air } action: { (_: Bool, now: Bool) in titleGone = now }
        .safeAreaInset(edge: .top, spacing: 0) { topBar(co, palette, current: current, pageName: pageName(current, summary)) }
        .mbClearsTabBar { ground(current, look, palette, dimmed: summary.header.lightsOff) }
        .toolbar(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden(true)
        .swipeBackEnabled(canStep: { returnSegment != nil }, step: { stepBack() })
        .onChange(of: store.segmentRequest) { _, request in applyRequest(request, co, e, tabs) }
        .environment(\.mbTrail, trail + [summary.title])
        .mbSheet(isPresented: $switcherOpen, title: "Your companies", detent: .page) {
            if let peers { switcherSheet(peers, e) }
        }
        .companyGrowthPage(isPresented: $growthOpen, companyID: companyID, customers: { jump(to: .customers, co, e) })
        .mbPhoneStyle(palette.appLook)
        .onAppear { store.coveredCompanies.remove(companyID); applyPart(tabs); openSalesForGuide(tabs) }
        .onDisappear { store.coveredCompanies.insert(companyID) }
    }

    @ViewBuilder private func ground(_ current: CompanyTab, _ look: CompanyFace, _ palette: CompanyPalette, dimmed: Bool) -> some View {
        if current == .team || current == .sales {
            palette.appLook.ground.ignoresSafeArea()
        } else {
            CompanyHeaderGround(face: look, dimmed: dimmed)
        }
    }

    private func pageName(_ current: CompanyTab, _ summary: CompanyPageSummary) -> String? {
        switch current {
        case .team: return CompanyTab.team.rawValue
        case .sales: return title(salesPart == .work && !summary.hasProjects ? .sales : salesPart, summary)
        case .dashboard, .manage, .results: return nil
        }
    }

    private var staffShortage: String? {
        guard let e = store.engine, let co = e.state.company(companyID), co.status != .setup,
              CompanyManagement.showsRoster(co), Self.availableSections(co, e).contains(.staff), e.state.staff(of: co).isEmpty,
              let bd = e.data.catalog[co.type], let need = CompanySetup.minimumTeam(co, bd), need.count > 0
        else { return nil }
        return "No staff yet"
    }

    private func headingAir(_ current: CompanyTab) -> CGFloat {
        if type.isAccessibilitySize { return 0 }
        switch current {
        case .dashboard, .results: return Self.pictureAir
        case .manage: return Self.manageAir
        case .team, .sales: return 0
        }
    }

    private func heading(_ look: CompanyFace, _ summary: CompanyPageSummary, _ air: CGFloat) -> some View {
        CompanyTitle(face: look, standing: summary.header.identity.standing, shortage: staffShortage)
            .padding(.top, MB.Space.l + air)
    }

    private func topBar(_ co: Company, _ palette: CompanyPalette, current: CompanyTab, pageName: String?) -> some View {
        HStack(spacing: MB.Space.s) {
            if !hidesBack {
                PictureButton(icon: .back, label: "Back") { leave() }
                    .accessibilityIdentifier("back-button")
                    .coachAnchor(.back)
            }
            if let pageName {
                VStack(alignment: .leading, spacing: 0) {
                    Text(pageName).mbText(.name, color: MB.ink).lineLimit(1).minimumScaleFactor(0.7).accessibilityAddTraits(.isHeader)
                    Text(co.name).mbText(.caption, color: MB.ink).lineLimit(1).minimumScaleFactor(0.7)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("company-page-" + current.id)
            } else if titleGone {
                Text(co.name)
                    .mbText(.name, color: MB.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("company-bar-name")
                    .transition(.opacity)
            } else {
                Spacer(minLength: MB.Space.s)
            }
            PictureButton(icon: .edit, label: "Change the company look") { store.push(.wardrobeBusiness(companyID)) }
                .accessibilityIdentifier("company-customise")
            if phoneHome != nil { MBAppTools(place: co.name) }
        }
        .padding(.horizontal, MB.Space.page)
        .padding(.vertical, MB.Space.xs)
        .background {
            palette.appLook.ground
                .overlay(alignment: .bottom) { palette.appLook.accent.opacity(0.35).frame(height: MB.Stroke.hair) }
                .ignoresSafeArea(edges: .top)
                .opacity(scrolled ? 1 : 0)
        }
        .animation(MBMotion.fade, value: scrolled)
        .animation(MBMotion.fade, value: titleGone)
    }

    static func stepTarget(_ steps: CompanyBackSteps, current: CompanyTab, hasManage: Bool) -> CompanyStop? {
        if let last = steps.stops.last { return last }
        return (current == .team || current == .sales) && hasManage ? CompanyStop(tab: .manage) : nil
    }

    private var hasManage: Bool {
        guard let e = store.engine, let co = e.state.company(companyID) else { return false }
        return Self.tabs(co, e).contains(.manage)
    }

    private var returnSegment: CompanyTab? {
        backSteps.canStepBack ? backSteps.stops.last?.tab : Self.stepTarget(backSteps, current: segment, hasManage: hasManage)?.tab
    }

    private func leave() {
        if returnSegment != nil { stepBack() } else if let back { back() } else { dismiss() }
    }

    static func remembered(_ held: CompanyTab?, leaving current: CompanyTab, for next: CompanyTab) -> CompanyTab? {
        guard next == .team || next == .sales else { return nil }
        return current == .team || current == .sales ? held : current
    }

    private func applyRequest(_ request: SegmentRequest?, _ co: Company, _ e: GameEngine, _ tabs: [CompanyTab]) {
        guard tabActive, let request, request.route.companyID == companyID else { return }
        let section: CompanySection
        var wanted: String?
        switch request.route {
        case .companyAt(_, let s): section = s
        case .companyPart(_, let s, let p): section = s; wanted = p
        default: return
        }
        guard let tab = Self.tab(for: section, co, e), tabs.contains(tab) else { return }
        switch CompanyLanding(rawValue: wanted ?? Self.landing(section) ?? "") {
        case .customers: salesPart = .customers
        case .work: salesPart = .work
        default: if section == .projects { salesPart = .work } else if tab == .sales { salesPart = .sales }
        }
        show(tab)
    }

    private func part(of tab: CompanyTab) -> CompanyTab { tab == .team || tab == .sales ? .manage : tab }

    private func bar(_ tabs: [CompanyTab], _ current: CompanyTab) -> some View {
        var parts: [(id: String, title: String)] = [(CompanyTab.dashboard.id, "Today")]
        if tabs.contains(.manage) || tabs.contains(.team) { parts.append((CompanyTab.manage.id, "Manage")) }
        parts.append((CompanyTab.results.id, "Results"))
        return CompanyPartsBar(parts: parts, selected: part(of: current).id) { (id: String) in
            if let t = CompanyTab.allCases.first(where: { (t: CompanyTab) -> Bool in t.id == id }) { show(t) }
        }
        .coachAnchor(.companyBar)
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
            if !peers.otherIDs.isEmpty {
                Text("Your companies").mbText(.caption, color: MB.inkSoft)
                ForEach(peers.otherIDs, id: \.self) { (id: Int) in companyRow(id, e) }
            }
        }
        .padding(.horizontal, MB.Space.page)
    }

    @ViewBuilder private func companyRow(_ id: Int, _ e: GameEngine) -> some View {
        if let co = e.state.company(id) {
            Button {
                switcherOpen = false
                store.switchCompany(to: Self.switched(to: id, segment: segment, salesPart: salesPart), carrying: backSteps)
            } label: {
                CompanyRow(identity: CompanyIdentity.mine(e, co), detail: e.cityName(co)) { EmptyView() }
            }
            .buttonStyle(MBPressStyle())
            .accessibilityIdentifier("company-switch-\(id)")
        }
    }

    static func switched(to id: Int, segment: CompanyTab, salesPart: SalesPart) -> NavRoute {
        switch segment {
        case .dashboard: return .company(id)
        case .manage: return .companyPart(id, .operations, segment.rawValue)
        case .team: return .companyPart(id, .staff, segment.rawValue)
        case .results: return .companyPart(id, .results, segment.rawValue)
        case .sales:
            switch salesPart {
            case .sales: return .companyPart(id, .salesMarket, segment.rawValue)
            case .customers: return .companyPart(id, .customers, CompanyLanding.customers.rawValue)
            case .work: return .companyPart(id, .projects, CompanyLanding.work.rawValue)
            }
        }
    }

    private func openOps(_ p: OpsPart) { store.push(.ops(companyID, p.rawValue)) }

    @ViewBuilder private func content(_ tab: CompanyTab, _ co: Company, _ e: GameEngine, _ summary: CompanyPageSummary) -> some View {
        switch tab {
        case .dashboard:
            today(co, e)
        case .team:
            CompanyTeam(engine: e, company: co)
        case .manage:
            manage(co, e)
        case .sales:
            salesContent(co, e, summary)
        case .results:
            BusinessResultsView(engine: e, company: co)
                .coachAnchor(.results)
        }
    }

    @ViewBuilder private func today(_ co: Company, _ e: GameEngine) -> some View {
        CompanyDashboard(engine: e, company: co,
                         openPage: { (p: CompanyLanding) in openPage(p, co, e) },
                         openTab: { (t: CompanyTab) in show(t) },
                         openOps: { (p: OpsPart) in openOps(p) })
        if FarmFactory.handles(co.type) { CompanyProductionCard(companyID: co.id) }
        ContractRowsCard(source: .business(co.id))
        if JointVenturePartnersCard.applies(co, e) {
            if store.levelOpen(.jointVentures) { JointVenturePartnersCard(engine: e, company: co) } else { LevelLockCard(feature: .jointVentures) }
        }
        if CompanySoftwareSection.applies(co, e) { CompanySoftwareRow(engine: e, company: co).id(co.id) }
    }

    @ViewBuilder private func manage(_ co: Company, _ e: GameEngine) -> some View {
        if Self.availableSections(co, e).contains(.operations) {
            runner(co, e)
            tiles(co, e)
        } else {
            let team: [ManageTile] = Self.availableSections(co, e).contains(.staff)
                ? [ManageTile(id: "company-tab-team", icon: .team, title: "Team", state: "", warning: false, target: .team)] : []
            CompanyManageGrid(tiles: team + ManageTile.housekeeping(companies: e.state.companies.count), open: { (t: ManageTile.Target) in open(t) })
            CompanyClub(engine: e, company: co)
        }
    }

    @ViewBuilder private func runner(_ co: Company, _ e: GameEngine) -> some View {
        if CompanyManagement.showsRoster(co) {
            ManagerHomeRow(companyID: co.id).mbCard(lift: .flat)
        }
        let reading: CompanyRunner.Reading = CompanyRunner.of(co, e)
        let line: String = reading.line
        let inRow: Bool = CompanyManagement.showsRoster(co) && (co.managerID != nil || reading.short == "Run by you")
        if !line.isEmpty && !inRow {
            Text(line).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func tiles(_ co: Company, _ e: GameEngine) -> some View {
        let id: Int = co.id
        let summary: ManageTilesSummary = store.summary("manageTiles.\(id)", live: tabActive) { (engine: GameEngine) -> ManageTilesSummary in
            ManageTilesSummary.make(engine, companyID: id, page: store.summary("coDashboard\(id)", live: tabActive) { (held: GameEngine) -> CompanyDashboardSummary in
                CompanyDashboardSummary.make(held, companyID: id, team: store.teamOverviewNow)
            })
        } ?? ManageTilesSummary.make(e, companyID: id)
        return CompanyManageGrid(tiles: summary.tiles, open: { (t: ManageTile.Target) in open(t) })
    }

    private func open(_ target: ManageTile.Target) {
        switch target {
        case .team: show(.team)
        case .sales: salesPart = .sales; show(.sales)
        case .customers: salesPart = .customers; show(.sales)
        case .work: salesPart = .work; show(.sales)
        case .stock: openStock()
        case .marketing: store.openCompany(companyID, section: .marketing)
        case .station(let st): openStation(st)
        case .growth: growthOpen = true
        case .services: store.push(.cityServices(.company(companyID)))
        case .settings: store.push(.companySettings(companyID))
        case .switchCompany: openSwitcher()
        }
    }

    private func openSwitcher() {
        guard let e = store.engine else { return }
        peers = GroupPeers.make(store, e, companyID: companyID)
        switcherOpen = true
    }

    private func openStock() {
        let goods: Bool = !(store.engine?.supplierGoods(companyID: companyID).isEmpty ?? true)
        if goods {
            store.openCompany(companyID, section: .suppliers)
        } else {
            salesPart = .sales
            show(.sales)
        }
    }

    private func openStation(_ st: StationSummary) {
        if let lock = st.lock {
            store.tellFeatureLocked(lock)
        } else if let target = st.target {
            openOps(target)
        } else if let leaf = st.leaf {
            store.openCompany(companyID, section: leaf)
        }
    }

    private func openPage(_ p: CompanyLanding, _ co: Company, _ e: GameEngine) {
        switch p {
        case .sales: salesPart = .sales; show(.sales)
        case .run: show(.manage)
        case .results: show(.results)
        case .customers: salesPart = .customers; show(.sales)
        case .work: salesPart = .work; show(.sales)
        }
    }

    private func show(_ t: CompanyTab) {
        guard store.engine?.state.company(companyID) != nil else { return }
        backSteps.move(from: here, to: t)
        if t != segment { NavMeter.begin("section") }
        withAnimation(MBMotion.enter) { segment = t }
    }

    private var here: CompanyStop { CompanyStop(tab: segment, part: salesPart, offset: mark.offset) }

    private func jump(to section: CompanySection, _ co: Company, _ e: GameEngine) {
        guard let t = Self.tab(for: section, co, e) else {
            store.openCompany(companyID, section: section)
            return
        }
        let from: CompanyStop = here
        if section == .customers { salesPart = .customers }
        if section == .salesMarket { salesPart = .sales }
        guard t != from.tab || salesPart != from.part else { return }
        backSteps.jump(from: from)
        NavMeter.begin("section")
        withAnimation(MBMotion.enter) {
            segment = t
            position.scrollTo(edge: .top)
        }
    }

    private func stepBack() {
        guard let stop = backSteps.back() ?? Self.stepTarget(backSteps, current: segment, hasManage: hasManage) else { return }
        NavMeter.begin("section")
        salesPart = stop.part
        withAnimation(MBMotion.enter) { segment = stop.tab }
        Task { @MainActor in position.scrollTo(y: stop.offset) }
    }

    @ViewBuilder private func salesContent(_ co: Company, _ e: GameEngine, _ summary: CompanyPageSummary) -> some View {
        if FarmFactory.handles(co.type) {
            CompanyGoodSalesSection(companyID: co.id)
            CompanyProductionCard(companyID: co.id)
        } else {
            salesParts(co, e, summary)
        }
    }

    @ViewBuilder private func salesParts(_ co: Company, _ e: GameEngine, _ summary: CompanyPageSummary) -> some View {
        let parts: [SalesPart] = SalesPart.allCases.filter { (p: SalesPart) -> Bool in p != .work || summary.hasProjects }
        let current: SalesPart = parts.contains(salesPart) ? salesPart : .sales
        MBSegmented(selection: $salesPart, items: parts, title: { (p: SalesPart) -> String in title(p, summary) }, style: .tabs,
                    label: "Sales sections", identifier: { (p: SalesPart) -> String in "sales-part-" + p.rawValue })
        VStack(alignment: .leading, spacing: MB.Space.gutter) {
            switch current {
            case .sales: CompanySales(engine: e, company: co)
            case .work: CompanyProjectsPage(engine: e, company: co)
            case .customers: CompanyCustomers(engine: e, company: co, jump: { (s: CompanySection) in jump(to: s, co, e) }).coachAnchor(.customersPage)
            }
        }
        .mbSectionSlide(current, in: parts, spacing: MB.Space.gutter)
    }

    private func title(_ part: SalesPart, _ summary: CompanyPageSummary) -> String {
        switch part {
        case .sales: return "Sales"
        case .work: return summary.workTitle
        case .customers: return "Customers"
        }
    }

    private func openSalesForGuide(_ tabs: [CompanyTab]) {
        guard part == nil, tabs.contains(.sales), store.tutorialStep == .setPrice else { return }
        segment = .sales
    }

    private func applyPart(_ tabs: [CompanyTab]) {
        guard !appliedPart else { return }
        appliedPart = true
        let carried: CompanyBackSteps? = store.takeCarriedSteps(for: companyID)
        if let part {
            if let t = CompanyTab(rawValue: part), tabs.contains(t) {
                segment = t
            } else if let p = CompanyLanding(rawValue: part) {
                if p == .customers { salesPart = .customers } else if p == .work { salesPart = .work }
            }
        }
        if let carried, segment == .team || segment == .sales { backSteps = carried }
    }

    static func tabs(_ co: Company, _ e: GameEngine) -> [CompanyTab] {
        let a = availableSections(co, e)
        var out: [CompanyTab] = [.dashboard]
        if a.contains(.staff) { out.append(.team) }
        if a.contains(.operations) || a.contains(.club) { out.append(.manage) }
        if a.contains(.operations) { out.append(.sales) }
        out.append(.results)
        return out
    }

    static func shown(_ segment: CompanyTab, in tabs: [CompanyTab]) -> CompanyTab {
        tabs.contains(segment) ? segment : .dashboard
    }

    static func isLeaf(_ s: CompanySection) -> Bool {
        switch s {
        case .market, .setup, .energy, .salmon, .club, .growth, .suppliers, .marketing, .software: return true
        default: return false
        }
    }

    static func tab(for section: CompanySection, _ co: Company, _ e: GameEngine) -> CompanyTab? {
        let a = availableSections(co, e)
        switch section {
        case .overview: return .dashboard
        case .staff: return a.contains(.staff) ? .team : .dashboard
        case .operations, .properties: return (a.contains(.operations) || a.contains(.club)) ? .manage : .dashboard
        case .club: return a.contains(.operations) ? nil : (a.contains(.club) ? .manage : .dashboard)
        case .salesMarket, .projects, .customers: return a.contains(.operations) ? .sales : .dashboard
        case .results: return .results
        default: return nil
        }
    }

    static func landing(_ section: CompanySection) -> String? {
        switch section {
        case .customers: return CompanyLanding.customers.rawValue
        case .results: return CompanyLanding.results.rawValue
        case .operations: return CompanyLanding.run.rawValue
        case .projects: return CompanyLanding.work.rawValue
        default: return nil
        }
    }

    static func hasProjects(_ co: Company, _ e: GameEngine) -> Bool {
        availableSections(co, e).contains(.projects)
    }

    static func workTitle(_ co: Company, _ e: GameEngine) -> String {
        e.projectBoard(companyID: co.id)?.isDeveloper == true ? "Developments" : "Jobs"
    }

    static func availableSections(_ co: Company, _ e: GameEngine) -> [CompanySection] {
        let family = e.tradeInfo(companyID: co.id)?.family
        var own: [CompanySection] = family == "rent" ? [.properties] : family == "project" ? [.projects] : []
        switch co.type {
        case "power", "oilgas": own = [.energy]
        case "salmon": own = [.salmon]
        case "club": own = [.club]
        default: break
        }
        if co.status == .setup { return own + [.setup, .overview, .results] }
        if co.type == "club" { return [.overview] + own + [.results] }
        let extra: Set<CompanySection> = [.projects, .properties, .energy, .salmon, .club, .growth, .salesMarket, .suppliers, .software]
        var list = CompanySection.allCases.filter { $0 != .setup && !extra.contains($0) }
        if !own.isEmpty { list.insert(contentsOf: own, at: 1) }
        return list
    }
}

@MainActor
struct GroupPeers {
    var entity: GroupEntity?
    var otherIDs: [Int]

    static func make(_ store: GameStore, _ e: GameEngine, companyID: Int) -> GroupPeers {
        let list: [GroupEntity] = GroupEntities.cached(store) ?? GroupEntities.build(e)
        let others: [Int] = list.map { (g: GroupEntity) -> Int in g.companyID }.filter { (id: Int) -> Bool in id != companyID && e.state.company(id) != nil }
        return GroupPeers(entity: GroupEntities.find(list, companyID: companyID), otherIDs: others)
    }

    func context(companyID: Int) -> String {
        let n: Int = otherIDs.count + 1
        return n > 1 ? "Your group \u{00B7} \(n) companies" : "Your group"
    }
}
