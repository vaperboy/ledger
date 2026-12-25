import SwiftUI
import GameCore
import Simulation

struct CompanySettingsScreen: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(GameStore.self) var store
    var companyID: Int
    @State private var page: CompanySettingsPage?
    @State private var growthOpen = false

    var body: some View {
        if let e = store.engine, let co = e.state.company(companyID) {
            MBScroll {
                switcher(e, co)
                grow(e, co)
                section("Settings") {
                    CompanySettings(engine: e, company: co, open: { (p: CompanySettingsPage) in page = p })
                }
                MBFeedbackRow(place: co.name)
            }
            .mbScreen(title: "More", subtitle: co.name)
            .environment(\.mbQuietHeader, true)
            .modifier(CompanyColours(companyID: companyID))
            .companyGrowthPage(isPresented: $growthOpen, companyID: companyID)
            .navigationDestination(item: $page) { (p: CompanySettingsPage) in destination(p).environment(store) }
        } else {
            MBEmptyState(drawing: .emptyCompanyGone, title: "This company no longer exists.", actionTitle: "Back", action: { dismiss() })
                .frame(maxWidth: .infinity, minHeight: 360)
                .padding(.top, MB.Space.xxl)
                .accessibilityIdentifier("empty-companyGone")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .mbScreen(title: "More")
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
        let total: Int = peers.otherIDs.count + 1
        if !peers.otherIDs.isEmpty || peers.entity != nil {
            section("Switch company") {
                let one = GridItem(.flexible(), spacing: MB.Space.s, alignment: .top)
                LazyVGrid(columns: [one, one], spacing: MB.Space.s) {
                    ForEach(shown, id: \.self) { (id: Int) in companyCard(e, id) }
                }
                if total > shown.count {
                    CompanyRowLink(title: "All \(total) companies", detail: "", id: "company-all", leading: {
                        MBIconView(.group, size: MB.Icon.m, color: MB.brass)
                    }, action: { store.selectTab(.group) })
                }
                if let g = peers.entity {
                    CompanyRowLink(title: "\(g.name) in Group", detail: "", id: "company-open-group", leading: {
                        MBIconView(.group, size: MB.Icon.m, color: MB.brass)
                    }, action: { store.push(.entity(g.id, .overview)) })
                }
            }
        }
    }

    static func cards(current: Int, others: [Int]) -> [Int] {
        [current] + Array(others.prefix(1))
    }

    @ViewBuilder private func companyCard(_ e: GameEngine, _ id: Int) -> some View {
        if let other = e.state.company(id) {
            let here: Bool = id == companyID
            let identity: CompanyIdentity = CompanyIdentity.mine(e, other)
            Button {
                MBHaptics.play(.select)
                if here { dismiss() } else { store.switchFromMore(to: id) }
            } label: {
                HStack(spacing: MB.Space.s) {
                    LogoTile(logoID: e.companyLogoID(companyID: id), tradeID: other.type, hue: e.companyStyle(companyID: id).theme,
                             mark: e.companyStyle(companyID: id).badge, size: 40)
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text(identity.name).mbText(.name, color: MB.ink).lineLimit(2).minimumScaleFactor(0.7)
                        Text(here ? "You are here" : e.cityName(other)).mbText(.caption, color: MB.inkSoft).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .padding(MB.Space.m)
                .frame(maxWidth: .infinity, minHeight: 72, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous).fill(MB.well))
                .overlay(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous).strokeBorder(here ? MB.brass : Color.clear, lineWidth: 2))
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
            ForEach(tiles) { (t: ManageTile) in
                CompanyRowLink(title: t.title, detail: t.state, warning: t.warning, id: t.id, leading: {
                    MBIconView(t.icon, size: MB.Icon.m, color: MB.brass)
                }, action: { open(t.target) })
            }
            ContractRowsCard(source: .business(co.id))
            if JointVenturePartnersCard.applies(co, e) {
                if store.levelOpen(.jointVentures) { JointVenturePartnersCard(engine: e, company: co) } else { LevelLockCard(feature: .jointVentures) }
            }
            if CompanySoftwareSection.applies(co, e) { CompanySoftwareRow(engine: e, company: co).id(co.id) }
        }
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
        case .team, .sales, .stock, .customers, .work, .marketing: break
        }
    }

    @ViewBuilder private func destination(_ p: CompanySettingsPage) -> some View {
        switch p {
        case .documents: CompanyDocumentsPage(companyID: companyID)
        case .owners: CompanyOwnersPage(companyID: companyID)
        case .manager: ManagerPage(companyID: companyID)
        case .closing: CompanyClosingPage(companyID: companyID)
        case .sale: CompanySalePage(companyID: companyID)
        case .closeForGood: CompanyCloseForGoodPage(companyID: companyID)
        }
    }
}
