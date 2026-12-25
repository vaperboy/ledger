import SwiftUI
import GameCore
import Simulation

struct CompanyRouteDestination: View {
    @Environment(GameStore.self) var store
    @Environment(\.horizontalSizeClass) private var sizeClass
    var route: NavRoute

    private var companyGround: SeasonReward? {
        guard let e = store.engine else { return nil }
        switch route {
        case .company(let id), .companyAt(let id, _), .companyPart(let id, _, _), .hire(let id), .ops(let id, _),
             .wardrobeBusiness(let id), .dealerAddons(let id), .companySettings(let id), .franchising(let id), .abroad(let id), .companyShows(let id):
            return LookKit.companyGround(e, id)
        case .entity(let id, _), .entityOwners(let id):
            let list: [GroupEntity] = GroupEntities.cached(store) ?? GroupEntities.build(e)
            return list.first(where: { (g: GroupEntity) -> Bool in g.id == id }).flatMap { (g: GroupEntity) -> SeasonReward? in LookKit.companyGround(e, g.companyID) }
        default:
            return nil
        }
    }

    private var placeLook: MBPopupLook? {
        guard let id = route.coloursOf, let e = store.engine, let look = CompanyColours.look(e, id) else { return nil }
        return .app(look)
    }

    private var barHidden: Bool { route.coversTabBar || sizeClass == .regular }

    private var phoneHome: (() -> Void)? {
        guard barHidden, route.homeTab == .phone, store.tabLockReason(.phone) == nil else { return nil }
        let s: GameStore = store
        return { s.goPhoneHome() }
    }

    var body: some View {
        Group {
            switch route {
            case .company, .companyAt, .companyPart, .ops, .wardrobeBusiness, .dealerAddons, .companySettings, .newCompany,
                 .hire, .franchising, .franchises, .abroad, .companyShows, .businessPlace, .productionPlan, .factory,
                 .allCompanies, .homeResults, .moneyTrouble, .bankTransaction, .bankLoans, .customise:
                CompanyRoutePage(route: route)
            case .hireTalk, .tenderTalk, .contractTalk, .reviewTalk, .dealChat, .loanTalk, .contractDeal, .contract:
                TalkRoutePage(route: route)
            case .plot, .buildProject, .building, .findLand, .landPlot, .rentPlot, .designBuilding, .extendBuilding,
                 .whoBuilds, .rentBuilding, .rentPlaces, .ownBuilding, .tenants, .sharedBuild, .funding:
                LandRoutePage(route: route)
            case .cityPlace, .cityResidents, .workerHome, .cityRecords, .cityLife, .cityStreet, .cityMeasures, .cityServices,
                 .house, .stayListing, .homesForSale, .homeOffer, .homeDesigns:
                CityRoutePage(route: route)
            case .market, .app, .appTab, .entity, .entityOwners, .groupPage, .box, .trophies,
                 .goldPacks, .storePage, .storeLook, .boxChances, .galleryEmpire, .gallery, .galleryStates:
                AppRoutePage(route: route)
            }
        }
        .onAppear { ScreenOpenTimer.end(route.key) }
        .environment(\.mbCompanyBackdrop, companyGround)
        .environment(\.mbTrail, route.trail)
        .environment(\.mbZoomRouted, true)
        .environment(\.mbPhoneHome, phoneHome)
        .environment(\.mbPlaceGround, route.placeGround)
        .mbArea(route.area)
        .mbPhoneStyle(route.look)
        .environment(\.mbPlaceLook, placeLook)
        .mbTabLive()
        .allowsHitTesting(store.isOnTop(route))
        .id(route)
    }
}

private struct CompanyRoutePage: View {
    @Environment(GameStore.self) private var store
    let route: NavRoute

    var body: some View {
        switch route {
        case .company(let id): CompanyDetailView(companyID: id)
        case .companyAt(let id, let sec): CompanyPage(companyID: id, section: sec, part: nil)
        case .companyPart(let id, let sec, let part): CompanyPage(companyID: id, section: sec, part: part)
        case .ops(let id, let part): OpsPageDestination(part: OpsPart(rawValue: part) ?? .equipment, companyID: id)
        case .wardrobeBusiness(let id): CompanyLookPage(companyID: id)
        case .dealerAddons(let id): DealerAddonsPage(companyID: id)
        case .companySettings(let id): CompanySettingsScreen(companyID: id)
        case .newCompany: NewCompanyRoute()
        case .hire(let id): HireWorkersView(companyID: id)
        case .franchising(let id): FranchisingScreen(companyID: id)
        case .bankTransaction(let id): BankTransactionDetailScreen(transactionID: id)
        case .customise: WardrobeView()
        case .abroad(let id): AbroadOptionsView(companyID: id)
        case .franchises: FranchisesView()
        case .productionPlan(let recipe): ProductionPlanScreen(recipeID: recipe)
        case .factory(let line): FactoryScreen(lineID: line)
        case .moneyTrouble: MoneyTroublePage()
        case .bankLoans: BankLoansPage()
        case .allCompanies: HomeCompaniesRoute()
        case .companyShows(let id): CompanyShowsPage(companyID: id, open: { (place: CompanyShowPlace) in place.open(in: store, companyID: id) })
        case .businessPlace(let id, let building): BusinessPlacePage(companyID: id, buildingID: building)
        case .homeResults: HomeResultsPage()
        default: EmptyView()
        }
    }
}

private struct TalkRoutePage: View {
    let route: NavRoute

    var body: some View {
        switch route {
        case .hireTalk(let r): HireTalkHost(companyID: r.companyID ?? 0, personID: r.personID, onHired: nil, request: r)
        case .tenderTalk(let bid):
            if bid.isVolume { TenderChatHost(bid: bid) } else { JobBidPage(bid: bid) }
        case .contractTalk(let c, let p, let t): ContractDiscussionHost(companyID: c, personID: p, startTopic: t)
        case .reviewTalk(let c, let p): OwnerReviewHost(companyID: c, personID: p)
        case .dealChat(let id, let name): DealChatHost(deal: id, otherName: name)
        case .loanTalk(let prefill): BankLoanApplyFlow(prefill: prefill)
        case .contractDeal(let purchase): ContractDealScreen(purchase: purchase)
        case .contract(let id): ContractAgreementScreen(contractID: id)
        default: EmptyView()
        }
    }
}

private struct LandRoutePage: View {
    let route: NavRoute

    var body: some View {
        switch route {
        case .plot(let id): PlotScreen(plotID: id)
        case .buildProject(let id): ProjectScreen(projectID: id)
        case .building(let id): BuildingScreen(buildingID: id)
        case .findLand(let kind): BuyLandScreen(kind: kind)
        case .landPlot(let city, let district, let kind): LandPlotScreen(city: city, district: district, kind: kind)
        case .rentPlot(let id): RentPlotScreen(plotID: id)
        case .designBuilding(let id): BuildHereScreen(plotID: id)
        case .extendBuilding(let id): ExtendBuildingScreen(buildingID: id)
        case .whoBuilds(let purchase): WhoBuildsScreen(purchase: purchase)
        case .rentBuilding(let id): RentBuildingScreen(buildingID: id)
        case .rentPlaces: RentPlacesScreen()
        case .tenants(let building): TownTenantPage(buildingID: building)
        case .ownBuilding(let placeID, let page): OwnBuildingScreen(placeID: placeID, page: page)
        case .sharedBuild(let shared): SharedBuildScreen(route: shared)
        case .funding(let ref): FundProjectScreen(ref: ref)
        default: EmptyView()
        }
    }
}

private struct CityRoutePage: View {
    let route: NavRoute

    var body: some View {
        switch route {
        case .cityPlace(let country, let city, let place): CityPlaceScreen(countryCode: country, cityID: city, placeID: place)
        case .cityResidents(let placeID): CityResidentsPage(placeID: placeID)
        case .workerHome(let company, let person): WorkerHomePage(companyID: company, employeeID: person)
        case .cityRecords(let country, let city): CityRecordsScreen(countryCode: country, cityID: city)
        case .cityLife(let page): CityLifeScreen(page: page)
        case .cityStreet(let country, let city): CityStreetScreen(countryCode: country, cityID: city)
        case .cityMeasures(let place): CityMeasuresScreen(placeID: place)
        case .house(let key): HomeEntry.screen(key)
        case .cityServices(let page): CityServicesPage(route: page)
        case .stayListing(let id): AirStayApp(single: id)
        case .homesForSale: HomesForSalePage()
        case .homeOffer(let id): HomesRouteView(route: .offer(id), done: {})
        case .homeDesigns: HomesRouteView(route: .designs, done: {})
        default: EmptyView()
        }
    }
}

private struct AppRoutePage: View {
    let route: NavRoute

    var body: some View {
        switch route {
        case .market: MarketApp()
        case .app(let app): PhoneAppScreen(app: app)
        case .appTab(let tab): PhoneAppScreen(app: tab.app, tab: tab)
        case .entity(let id, let section): GroupEntityScreen(entityID: id, section: section)
        case .entityOwners(let id): GroupEntityOwnersScreen(entityID: id)
        case .groupPage(let page): GroupPageScreen(page: page)
        #if DEBUG
        case .galleryEmpire(let id): GalleryEmpireStage(sampleID: id)
        case .gallery: GalleryScreen()
        case .galleryStates: StatesGallery()
        #else
        case .galleryEmpire, .gallery, .galleryStates: EmptyView()
        #endif
        case .box(let kind): BoxView(kind: kind).storeGround()
        case .trophies: TrophyShowcase()
        case .goldPacks: GoldPacksPage().storeGround()
        case .storePage(let page): StoreSubPage(page: page).storeGround()
        case .storeLook(let id): StoreLookPage(id: id).storeGround()
        case .boxChances(let kind): StoreBoxChancesPage(kind: kind).storeGround()
        default: EmptyView()
        }
    }
}

private struct RouteDestinations: ViewModifier {
    func body(content: Content) -> some View {
        content
            .navigationDestination(for: NavRoute.self) { route in
                CompanyRouteDestination(route: route)
                    .modifier(MBZoomPage(source: MBZoomTaps.shared.claimed(route)))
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
            } else if section == .growth || section == .suppliers || section == .software || CompanyDetailView.availableSections(co, e).contains(section) {
                CompanySectionScreen(companyID: companyID, section: section)
            } else {
                CompanyDetailView(companyID: companyID)
            }
        } else {
            CompanyDetailView(companyID: companyID)
        }
    }
}
