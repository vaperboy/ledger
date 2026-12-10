import SwiftUI
import GameCore
import Simulation

struct CompanyRouteDestination: View {
    @Environment(GameStore.self) var store
    var route: NavRoute

    private var companyGround: SeasonReward? {
        guard let e = store.engine else { return nil }
        switch route {
        case .company(let id), .companyAt(let id, _), .companyPart(let id, _, _), .hire(let id), .ops(let id, _),
             .companyCustomise(let id), .dealerAddons(let id), .companySettings(let id), .franchising(let id), .abroad(let id):
            return LookKit.companyGround(e, id)
        case .entity(let id, _):
            let list: [GroupEntity] = GroupEntities.cached(store) ?? GroupEntities.build(e)
            return list.first(where: { (g: GroupEntity) -> Bool in g.id == id }).flatMap { (g: GroupEntity) -> SeasonReward? in LookKit.companyGround(e, g.companyID) }
        default:
            return nil
        }
    }

    private var phoneHome: (() -> Void)? {
        guard route.homeTab == .phone, store.tabLockReason(.phone) == nil else { return nil }
        let s: GameStore = store
        return { s.goPhoneHome() }
    }

    var body: some View {
        Group {
            switch route {
            case .company(let id): CompanyDetailView(companyID: id)
            case .companyAt(let id, let sec): CompanyPage(companyID: id, section: sec, part: nil)
            case .companyPart(let id, let sec, let part): CompanyPage(companyID: id, section: sec, part: part)
            case .ops(let id, let part): OpsPageDestination(part: OpsPart(rawValue: part) ?? .supply, companyID: id)
            case .companyCustomise(let id): CompanyCustomiseView(companyID: id)
            case .dealerAddons(let id): DealerAddonsPage(companyID: id)
            case .companySettings(let id): CompanySettingsScreen(companyID: id)
            case .newCompany: NewCompanyRoute()
            case .hire(let id): HireWorkersView(companyID: id)
            case .market: MarketApp()
            case .app(let app): PhoneAppScreen(app: app)
            case .appTab(let tab): PhoneAppScreen(app: tab.app, tab: tab)
            case .entity(let id, let section): GroupEntityScreen(entityID: id, section: section)
            case .supplier(let id, let subject):
                SupplierProfileScreen(companyID: id, subject: SupplierSubject(id: subject) ?? .line(subject))
            case .supplierOwner(let ref):
                SupplierOwnerProfile(ref: ref)
            case .franchising(let id): FranchisingScreen(companyID: id)
            case .startup(let id): StartupPageView(startupID: id)
            case .galleryEmpire(let id): GalleryEmpireStage(sampleID: id)
            case .cabinet: CabinetView()
            case .customise: CustomiseView()
            case .gallery: GalleryScreen()
            case .saves: SaveSlotsView().mbScreen(title: "Saved careers", subtitle: "Each one is its own career", showsBack: true)
            case .galleryStates: StatesGallery()
            case .abroad(let id): AbroadOptionsView(companyID: id)
            case .hireTalk(let r): HireTalkHost(companyID: r.companyID ?? 0, personID: r.personID, onHired: nil, request: r)
            case .tenderTalk(let bid): TenderChatHost(bid: bid)
            case .contractTalk(let c, let p, let t): ContractDiscussionHost(companyID: c, personID: p, startTopic: t)
            case .reviewTalk(let c, let p): OwnerReviewHost(companyID: c, personID: p)
            case .buyerTalk(let c, let o): BuyerTalkSheet(companyID: c, offerID: o)
            case .dealChat(let id, let name): DealChatHost(deal: id, otherName: name)
            case .loanTalk(let prefill): BankLoanApplyFlow(prefill: prefill)
            case .box(let kind): BoxView(kind: kind)
            case .trophies: TrophyShowcase()
            case .storeShelf: StoreShelfView()
            case .franchises: FranchisesView()
            case .companiesForSale: CompaniesForSaleView()
            case .plot(let id): PlotScreen(plotID: id)
            case .buildProject(let id): ProjectScreen(projectID: id)
            case .building(let id): BuildingScreen(buildingID: id)
            }
        }
        .onAppear { ScreenOpenTimer.end(route.key) }
        .mbGrowDestination(route)
        .environment(\.mbCompanyBackdrop, companyGround)
        .environment(\.mbTravelKey, route.key)
        .environment(\.mbTrail, route.trail)
        .environment(\.mbPhoneHome, phoneHome)
        .mbArea(route.area)
        .mbTabLive()
        .id(route)
    }
}

private struct RouteDestinations: ViewModifier {
    @Namespace private var zoomNS

    func body(content: Content) -> some View {
        content
            .environment(\.mbZoomNamespace, zoomNS)
            .navigationDestination(for: NavRoute.self) { route in
                CompanyRouteDestination(route: route).environment(\.mbZoomNamespace, zoomNS)
            }
    }
}

extension View {
    func companyRouteDestinations() -> some View {
        modifier(RouteDestinations())
    }
}

struct CompanyPage: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    var section: CompanySection
    var part: String?

    var body: some View {
        if let e = store.engine, let co = e.state.company(companyID) {
            if let tab = CompanyDetailView.tab(for: section, co, e) {
                CompanyDetailView(companyID: companyID, initial: tab, part: part ?? CompanyDetailView.landing(section))
            } else if section == .growth || CompanyDetailView.availableSections(co, e).contains(section) {
                CompanySectionScreen(companyID: companyID, section: section)
            } else {
                CompanyDetailView(companyID: companyID)
            }
        } else {
            CompanyDetailView(companyID: companyID)
        }
    }
}
