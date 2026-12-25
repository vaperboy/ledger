import SwiftUI
import GameCore
import Simulation
import Businesses
import Property

enum NavRoute: Hashable {
    case company(Int)
    case newCompany, market
    case companyAt(Int, CompanySection)
    case companyPart(Int, CompanySection, String)
    case ops(Int, String)
    case wardrobeBusiness(Int)
    case dealerAddons(Int)
    case companySettings(Int)
    case hire(Int)
    case app(PhoneApp)
    case appTab(PhoneTab)
    case entity(String, GroupSection)
    case entityOwners(String)
    case groupPage(GroupPage)
    case franchising(Int)
    case galleryEmpire(String)
    case customise
    case gallery
    case galleryStates
    case abroad(Int)
    case hireTalk(HireRequest)
    case tenderTalk(TenderBid)
    case contractTalk(Int, Int, ContractTalk.Topic?)
    case reviewTalk(Int, Int)
    case dealChat(String, String)
    case loanTalk(Double?)
    case bankTransaction(String)
    case box(BoxKind)
    case trophies
    case franchises
    case plot(Int)
    case buildProject(Int)
    case building(Int)
    case productionPlan(String)
    case factory(Int)
    case contractDeal(ContractPurchase)
    case contract(Int)
    case findLand(BuildingKind?)
    case landPlot(String, String, BuildingKind)
    case rentPlot(Int)
    case designBuilding(Int)
    case extendBuilding(Int)
    case whoBuilds(ContractPurchase)
    case rentBuilding(Int)
    case rentPlaces
    case cityPlace(countryCode: String, cityID: String, placeID: String)
    case cityRecords(countryCode: String, cityID: String)
    case cityLife(CityLifePage)
    case cityResidents(placeID: String)
    case workerHome(Int, Int)
    case tenants(Int)
    case sharedBuild(SharedBuildRoute)
    case cityStreet(countryCode: String, cityID: String)
    case cityMeasures(placeID: String)
    case ownBuilding(String, OwnBuildingPage)
    case moneyTrouble
    case bankLoans
    case allCompanies
    case house(String)
    case cityServices(CityServicesRoute)
    case funding(String)
    case stayListing(String)
    case homesForSale
    case homeOffer(String)
    case homeDesigns
    case companyShows(Int)
    case businessPlace(Int, Int)
    case goldPacks
    case storePage(StorePage)
    case storeLook(String)
    case boxChances(BoxKind)
    case homeResults

    var key: String {
        switch self {
        case .company(let id): return "company.\(id)"
        case .companyAt(let id, let s), .companyPart(let id, let s, _): return CompanyDetailView.isLeaf(s) ? "company.\(id).\(s.rawValue)" : "company.\(id)"
        case .ops(let id, let part): return "company.\(id).ops.\(part)"
        case .wardrobeBusiness(let id): return "company.\(id).wardrobe"
        case .dealerAddons(let id): return "company.\(id).addons"
        case .companySettings(let id): return "company.\(id).settings"
        case .newCompany: return "newCompany"
        case .hire(let id): return "hire.\(id)"
        case .market: return "market"
        case .app(let app): return "app.\(app.rawValue)"
        case .appTab(let tab): return "app.\(tab.app.rawValue)"
        case .entity(let id, _): return "entity.\(id)"
        case .entityOwners(let id): return "entityOwners.\(id)"
        case .groupPage(let page): return "group.\(page.rawValue)"
        case .franchising(let id): return "franchising.\(id)"
        case .galleryEmpire(let id): return "galleryEmpire.\(id)"
        case .customise: return "customise"
        case .gallery: return "gallery"
        case .galleryStates: return "gallery.states"
        case .box(let kind): return "box.\(kind.rawValue)"
        case .trophies: return "trophies"
        case .franchises: return "franchises"
        case .plot(let id): return "build.plot.\(id)"
        case .buildProject(let id): return "build.project.\(id)"
        case .building(let id): return "build.building.\(id)"
        case .productionPlan(let recipe): return "build.plan.\(recipe)"
        case .factory(let line): return "build.factory.\(line)"
        case .contractDeal: return "contract.deal"
        case .contract(let id): return "contract.\(id)"
        case .findLand: return "build.findLand"
        case .landPlot(let city, let district, _): return "build.landPlot.\(city).\(district)"
        case .rentPlot(let id): return "build.rentPlot.\(id)"
        case .designBuilding(let id): return "build.design.\(id)"
        case .extendBuilding(let id): return "build.extend.\(id)"
        case .whoBuilds: return "build.whoBuilds"
        case .rentBuilding(let id): return "build.rentBuilding.\(id)"
        case .rentPlaces: return "build.rentPlaces"
        case .cityPlace(_, _, let placeID): return "build.cityPlace.\(placeID)"
        case .cityRecords(_, let city): return "build.cityRecords.\(city)"
        case .cityLife(let page): return "build." + page.key
        case .cityResidents(let placeID): return "build.residents.\(placeID)"
        case .workerHome(_, let person): return "team.home.\(person)"
        case .tenants(let id): return "build.tenants.\(id)"
        case .sharedBuild(let route): return route.key
        case .cityStreet(_, let city): return "build.cityStreet.\(city)"
        case .cityMeasures(let place): return "build.cityMeasures.\(place)"
        case .ownBuilding(let placeID, let page): return "build.own.\(placeID).\(page)"
        case .moneyTrouble: return "money.trouble"
        case .bankLoans: return "money.loans"
        case .funding(let ref): return "funding.\(ref)"
        case .stayListing(let id): return "airStay.listing.\(id)"
        case .homesForSale: return "homes.forSale"
        case .homeOffer(let id): return "homes.offer.\(id)"
        case .homeDesigns: return "homes.designs"
        case .companyShows(let id): return "company.\(id).shows"
        case .businessPlace(let id, let building): return "company.\(id).place.\(building)"
        case .goldPacks: return "store.gold"
        case .storePage(let page): return "store." + page.rawValue
        case .storeLook(let id): return "store.look.\(id)"
        case .boxChances(let kind): return "store.chances.\(kind.rawValue)"
        case .homeResults: return "home.results"
        case .allCompanies: return "companies.all"
        case .house(let key): return key.isEmpty ? "house" : "house.\(key)"
        case .cityServices(let page): return "services.\(page.key)"
        case .abroad(let id): return "abroad.\(id)"
        case .hireTalk(let r): return "hireTalk.\(r.personID)"
        case .tenderTalk(let bid): return "tenderTalk.\(bid.id)"
        case .contractTalk(let c, let p, _): return "contractTalk.\(c).\(p)"
        case .reviewTalk(let c, let p): return "reviewTalk.\(c).\(p)"
        case .dealChat(let id, _): return "dealChat.\(id)"
        case .loanTalk: return "loanTalk"
        case .bankTransaction(let id): return "bankTransaction.\(id)"
        }
    }

    var companyID: Int? {
        switch self {
        case .company(let id), .companyAt(let id, _), .companyPart(let id, _, _), .abroad(let id),
             .wardrobeBusiness(let id), .dealerAddons(let id), .companySettings(let id):
            return id
        default: return nil
        }
    }

    var isCompanyPage: Bool {
        switch self {
        case .company, .companyAt, .companyPart: return true
        default: return false
        }
    }

    var coloursOf: Int? {
        switch self {
        case .ops(let id, _), .hire(let id), .cityServices(.company(let id)): return id
        default: return companyID
        }
    }

    static func make(_ id: Int, _ section: CompanySection?, _ part: String?) -> NavRoute {
        guard let section else { return .company(id) }
        if section == .properties { return .companyPart(id, .operations, OpsPart.premises.rawValue) }
        if let part, !part.isEmpty { return .companyPart(id, section, part) }
        return .companyAt(id, section)
    }
}

typealias CompanyRoute = NavRoute

struct SegmentRequest: Equatable {
    var route: NavRoute
    var count: Int
}

extension CompanySection {
    var isCompanySegment: Bool {
        switch self {
        case .staff, .operations, .results, .salesMarket, .projects, .customers: return true
        default: return false
        }
    }
}

extension GameStore {
    @discardableResult func openLadderLink(_ link: String) -> Bool {
        if ["inbox", "news", "market", "techPro", "competition"].contains(link), let target = PhoneLink(key: link) { open(target); return true }
        if link == "achievements" { openProfile(); return true }
        if link == "newCompany" { push(.newCompany); return true }
        guard let id = ladderCompany(for: link) else {
            if ["sales", "hire", "marketing", "money", "company", "management", "customers"].contains(link) { push(.newCompany); return true }
            return false
        }
        switch link {
        case "sales": openCompany(id, section: .salesMarket)
        case "hire": openHire(companyID: id)
        case "marketing": openCompany(id, section: .marketing)
        case "money": openCompany(id, section: .results)
        case "company": openCompany(id)
        case "management": openCompany(id, section: .operations)
        case "customers": openCompany(id, section: .customers)
        default: return false
        }
        return true
    }

    func ladderCompany(for link: String) -> Int? {
        guard let e = engine else { return nil }
        let live: [Company] = e.state.companies.filter { $0.status.isLive }
        let pick: Company?
        switch link {
        case "hire": pick = live.min { (a: Company, b: Company) -> Bool in e.state.staff(of: a).count < e.state.staff(of: b).count }
        case "marketing": pick = live.min { (a: Company, b: Company) -> Bool in a.awareness < b.awareness }
        case "money": pick = live.first
        case "sales", "customers", "management": pick = live.min { (a: Company, b: Company) -> Bool in a.reputation < b.reputation }
        default: pick = live.first
        }
        return pick?.id
    }
}

extension GameEngine {
    func displayText(_ text: String, companyID: Int = 0) -> String { localized(text, companyID: companyID) }
}

struct SidebarLabel: View {
    var title: String
    var icon: MBIcon
    var body: some View {
        Label {
            Text(title)
        } icon: {
            MBIconView(icon, size: MB.Icon.m, color: MB.inkSoft).frame(width: 28, alignment: .center)
        }
    }
}
