import SwiftUI
import GameCore
import Businesses
import Simulation

struct CompanySettingsScreen: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(GameStore.self) var store
    @Environment(\.dynamicTypeSize) private var type
    var companyID: Int
    @State private var page: CompanySettingsPage?
    @State private var growthOpen = false

    var body: some View {
        if let e = store.engine, let co = e.state.company(companyID) {
            MBScroll {
                CompanyPageArt(height: 200) { CompanyBackdrop(backdropID: e.companyBackdrop(companyID: co.id), tradeID: co.type) }
                CompanySettings(engine: e, company: co, open: { (p: CompanySettingsPage) in page = p })
                if co.status.isLive { grow(e, co) }
                switcher(e, co)
                MBFeedbackRow(place: co.name, oneLine: true)
            }
            .mbScreen(title: "Settings", subtitle: co.name)
            .environment(\.mbQuietHeader, true)
            .modifier(CompanyColours(companyID: companyID))
            .companyGrowthPage(isPresented: $growthOpen, companyID: companyID)
            .navigationDestination(item: $page) { (p: CompanySettingsPage) in destination(p).environment(store) }
        } else {
            MBEmptyState(drawing: .emptyCompanyGone, title: "This company no longer exists.", actionTitle: "Back", action: { dismiss() })
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityIdentifier("empty-companyGone")
                .mbScreen(title: "Settings")
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(title).mbText(.caption, color: MB.inkSoft)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func switcher(_ e: GameEngine, _ co: Company) -> some View {
        let peers: GroupPeers = GroupPeers.make(store, e, companyID: companyID)
        let shown: [Int] = Self.cards(current: co.id, others: peers.otherIDs)
        if !peers.otherIDs.isEmpty || peers.entity != nil {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                HStack {
                    Text("Switch company").mbText(.caption, color: MB.inkSoft)
                    Spacer(minLength: MB.Space.s)
                    Button { MBHaptics.play(.select); page = .companies } label: {
                        Text("See all").mbText(.bodyStrong, color: MB.brass)
                            .frame(minHeight: MB.Space.touch)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(MBPressStyle())
                    .accessibilityIdentifier("company-all")
                }
                let one = GridItem(.flexible(), spacing: MB.Space.s, alignment: .top)
                LazyVGrid(columns: type.isAccessibilitySize ? [one] : [one, one], spacing: MB.Space.s) {
                    ForEach(shown, id: \.self) { (id: Int) in companyCard(e, id) }
                }
            }
        }
    }

    static func cards(current: Int, others: [Int]) -> [Int] {
        [current] + Array(others.prefix(1))
    }

    static func stateWord(_ co: Company) -> String {
        switch co.status {
        case .open: return "Open"
        case .closed: return "Closed"
        case .setup: return "Setting up"
        case .sold: return "Sold"
        case .bust: return "Shut down"
        }
    }

    @ViewBuilder private func companyCard(_ e: GameEngine, _ id: Int) -> some View {
        if let other = e.state.company(id) {
            let here: Bool = id == companyID
            let shape = RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous)
            Button {
                MBHaptics.play(.select)
                if here { dismiss() } else { store.switchFromMore(to: id) }
            } label: {
                HStack(spacing: MB.Space.s) {
                    LogoTile(logoID: e.companyLogoID(companyID: id), tradeID: other.type, hue: e.companyStyle(companyID: id).theme,
                             mark: e.companyStyle(companyID: id).badge, size: 40)
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text(other.name).mbText(.name, color: MB.ink).lineLimit(2).minimumScaleFactor(0.7)
                        Text(here ? "You are here" : Self.stateWord(other)).mbText(.caption, color: MB.inkSoft).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .padding(MB.Space.m)
                .frame(maxWidth: .infinity, minHeight: 72, alignment: .leading)
                .background(shape.fill(MB.well))
                .overlay(shape.strokeBorder(here ? MB.brass : Color.clear, lineWidth: MB.Stroke.icon))
                .contentShape(Rectangle())
            }
            .buttonStyle(MBPressStyle())
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("company-switch-\(id)")
        }
    }

    @ViewBuilder private func grow(_ e: GameEngine, _ co: Company) -> some View {
        let tiles: [ManageTile] = ManageTilesSummary.make(e, companyID: companyID).more
        let needs: [CompanyDashboardSummary.Issue] = CompanyDashboardSummary.make(e, companyID: companyID, team: store.teamOverviewNow).issues
        if needs.count > 1 {
            section("Needs you") {
                ForEach(needs) { (i: CompanyDashboardSummary.Issue) in
                    CompanyRowLink(title: i.title, detail: i.sub, id: "company-needs-" + i.id, leading: {
                        CompanySlot { MBIconView(i.icon, size: MB.Icon.s, color: i.tone == .loss ? MB.loss : MB.caution) }
                    }, action: { run(i.target) })
                }
            }
        }
        section("Grow") {
            MBRowStack(inset: 0) {
                ForEach(tiles) { (t: ManageTile) in
                    MBMoreRow(icon: t.icon, title: t.id == "manage-places" ? "Places, here and abroad" : t.title,
                              value: t.id == "manage-places" ? placesWords(e, co) : t.state, warning: t.warning, id: t.id) { open(t.target) }
                }
            }
            if co.status != .closed {
                ContractRowsCard(source: .business(co.id))
                if JointVenturePartnersCard.applies(co, e) {
                    if store.levelOpen(.jointVentures) { JointVenturePartnersCard(engine: e, company: co) } else { LevelLockCard(feature: .jointVentures) }
                }
                if CompanySoftwareSection.applies(co, e) { CompanySoftwareRow(engine: e, company: co).id(co.id) }
            }
        }
    }

    private func placesWords(_ e: GameEngine, _ co: Company) -> String {
        "\(max(1, e.locationLines(companyID: co.id).count)) in \(e.cityName(co))"
    }

    private func run(_ target: CompanyDashboardSummary.Target) {
        switch target {
        case .ops(let p): store.push(.ops(companyID, p.rawValue))
        case .tab(let t): store.push(.companyPart(companyID, .staff, t.rawValue))
        case .page(let p): store.push(.companyPart(companyID, .salesMarket, p.rawValue))
        case .results: store.push(.companyPart(companyID, .results, CompanyTab.results.rawValue))
        case .hire: store.push(.hire(companyID))
        case .settings: page = .closing
        case .message(let id): store.openMessage(id)
        case .setup: store.openCompany(companyID, section: .setup)
        }
    }

    private func open(_ target: ManageTile.Target) {
        switch target {
        case .growth: growthOpen = true
        case .services: store.push(.cityServices(.company(companyID)))
        case .station(let st):
            if let lock = st.lock {
                store.tellFeatureLocked(lock)
            } else if let target = st.target {
                store.push(.ops(companyID, target.rawValue))
            } else if let leaf = st.leaf {
                store.openCompany(companyID, section: leaf)
            }
        case .team, .sales, .stock, .customers, .work, .marketing, .more: break
        }
    }

    @ViewBuilder private func destination(_ p: CompanySettingsPage) -> some View {
        switch p {
        case .documents: CompanyDocumentsPage(companyID: companyID)
        case .name: CompanyNamePage(companyID: companyID)
        case .owners: CompanyOwnersPage(companyID: companyID)
        case .manager: ManagerPage(companyID: companyID)
        case .closing: CompanyClosingPage(companyID: companyID)
        case .sale: CompanySalePage(companyID: companyID)
        case .closeForGood: CompanyCloseForGoodPage(companyID: companyID)
        case .companies: CompanySwitchPage(companyID: companyID)
        case .running: CompanyRunningPage(companyID: companyID)
        }
    }
}

struct CompanySwitchPage: View {
    @Environment(GameStore.self) var store
    @Environment(\.dismiss) private var dismiss
    var companyID: Int

    var body: some View {
        MBScroll {
            if let e = store.engine, let co = e.state.company(companyID) { content(e, co) }
        }
        .mbScreen(title: "Your companies")
        .modifier(CompanyColours(companyID: companyID))
    }

    @ViewBuilder private func content(_ e: GameEngine, _ co: Company) -> some View {
        let peers: GroupPeers = GroupPeers.make(store, e, companyID: companyID)
        let ids: [Int] = (co.status.isLive ? [co.id] : []) + peers.otherIDs
        let slim: Bool = ids.count > 2
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(co.status.isLive ? "You are in \(co.name)." : "Pick a company.").mbText(.screenTitle, color: MB.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text("Tap another one. It opens on \(tabName), like here.").mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        ForEach(ids, id: \.self) { (id: Int) in card(e, id, slim: slim) }
        if let g = peers.entity {
            MBHairline()
            CompanyRowLink(title: "\(g.name) in Group", detail: "What it is worth and who owns it", id: "company-open-group", leading: {
                MBIconView(.group, size: MB.Icon.m, color: MB.brass)
            }, action: { store.push(.entity(g.id, .overview)) })
        }
    }

    private var tabName: String {
        switch store.moreOrigin?.stop.tab ?? .dashboard {
        case .dashboard: return "Today"
        case .manage: return CompanyTab.manage.rawValue
        case .team: return CompanyTab.team.rawValue
        case .sales: return CompanyTab.sales.rawValue
        case .results: return CompanyTab.results.rawValue
        }
    }

    @ViewBuilder private func card(_ e: GameEngine, _ id: Int, slim: Bool) -> some View {
        if let other = e.state.company(id) {
            let here: Bool = id == companyID
            Button {
                MBHaptics.play(.select)
                if here { dismiss() } else { store.switchFromMore(to: id) }
            } label: {
                CompanyPictureCard(face: CompanyFace.of(e, other), height: slim ? 80 : 232, slim: slim, note: here ? "You are here" : "",
                              chevron: !here, outlined: here)
            }
            .buttonStyle(MBPressStyle())
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("company-switch-\(id)")
        }
    }
}

struct CompanyRunningPage: View {
    @Environment(GameStore.self) var store
    var companyID: Int

    var body: some View {
        MBTaskPage(title: "Still running", subtitle: store.engine?.state.company(companyID)?.name ?? "") {
            if let e = store.engine, let co = e.state.company(companyID) {
                VStack(alignment: .leading, spacing: MB.Space.l) {
                    ContractRowsCard(source: .business(co.id))
                    if JointVenturePartnersCard.applies(co, e) {
                        if store.levelOpen(.jointVentures) { JointVenturePartnersCard(engine: e, company: co) } else { LevelLockCard(feature: .jointVentures) }
                    }
                    if CompanySoftwareSection.applies(co, e) { CompanySoftwareRow(engine: e, company: co).id(co.id) }
                    if FarmFactory.handles(co.type) { CompanyProductionCard(companyID: co.id) }
                }
            }
        }
        .modifier(CompanyColours(companyID: companyID))
    }

    static func line(_ e: GameEngine, _ co: Company) -> String {
        var parts: [String] = []
        let contracts: Int = e.state.openContracts(ofBusiness: co.id).count
        if contracts > 0 { parts.append(contracts == 1 ? "1 contract" : "\(contracts) contracts") }
        if JointVenturePartnersCard.applies(co, e) { parts.append("partners") }
        if CompanySoftwareSection.applies(co, e) { parts.append("software") }
        if FarmFactory.handles(co.type) { parts.append("production") }
        guard let last = parts.last else { return "" }
        return parts.count == 1 ? last : parts.dropLast().joined(separator: ", ") + " and " + last
    }
}
