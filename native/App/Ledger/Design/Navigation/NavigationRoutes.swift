import SwiftUI
import GameCore
import Simulation
import Businesses

enum NavRoute: Hashable {
    case company(Int)
    case newCompany, market
    case companyAt(Int, CompanySection)
    case companyPart(Int, CompanySection, String)
    case ops(Int, String)
    case companyCustomise(Int)
    case dealerAddons(Int)
    case companySettings(Int)
    case hire(Int)
    case app(PhoneApp)
    case appTab(PhoneTab)
    case entity(String, GroupSection)
    case suppliers
    case supplier(Int, String)
    case supplierOwner(SupplierOwnerRef)
    case chain(Int)
    case franchising(Int)
    case startup(String)
    case galleryEmpire(String)
    case cabinet, customise
    case gallery
    case saves
    case galleryStates
    case decisionChat(Int)
    case abroad(Int)
    case hireTalk(HireRequest)
    case tenderTalk(TenderBid)
    case contractTalk(Int, Int, ContractTalk.Topic?)
    case reviewTalk(Int, Int)
    case buyerTalk(Int, Int)
    case dealChat(String, String)
    case bankerTalk(Int)
    case loanTalk(Double?)
    case box(BoxKind)
    case trophies
    case storeShelf
    case franchises
    case companiesForSale

    var key: String {
        switch self {
        case .company(let id): return "company.\(id)"
        case .companyAt(let id, let s), .companyPart(let id, let s, _): return CompanyDetailView.isLeaf(s) ? "company.\(id).\(s.rawValue)" : "company.\(id)"
        case .ops(let id, let part): return "company.\(id).ops.\(part)"
        case .companyCustomise(let id): return "company.\(id).customise"
        case .dealerAddons(let id): return "company.\(id).addons"
        case .companySettings(let id): return "company.\(id).settings"
        case .newCompany: return "newCompany"
        case .hire(let id): return "hire.\(id)"
        case .market: return "market"
        case .app(let app): return "app.\(app.rawValue)"
        case .appTab(let tab): return "app.\(tab.app.rawValue)"
        case .entity(let id, _): return "entity.\(id)"
        case .suppliers: return "suppliers"
        case .supplier(let id, let subject): return "supplier.\(id).\(subject)"
        case .supplierOwner(let r): return "supplierOwner.\(r.code).\(r.company)"
        case .chain(let id): return "chain.\(id)"
        case .franchising(let id): return "franchising.\(id)"
        case .startup(let id): return "startup.\(id)"
        case .galleryEmpire(let id): return "galleryEmpire.\(id)"
        case .cabinet: return "cabinet"
        case .customise: return "customise"
        case .gallery: return "gallery"
        case .saves: return "saves"
        case .galleryStates: return "gallery.states"
        case .box(let kind): return "box.\(kind.rawValue)"
        case .trophies: return "trophies"
        case .storeShelf: return "storeShelf"
        case .franchises: return "franchises"
        case .companiesForSale: return "companiesForSale"
        case .decisionChat(let id): return "decisionChat.\(id)"
        case .abroad(let id): return "abroad.\(id)"
        case .hireTalk(let r): return "hireTalk.\(r.personID)"
        case .tenderTalk(let bid): return "tenderTalk.\(bid.id)"
        case .contractTalk(let c, let p, _): return "contractTalk.\(c).\(p)"
        case .reviewTalk(let c, let p): return "reviewTalk.\(c).\(p)"
        case .buyerTalk(let c, let o): return "buyerTalk.\(c).\(o)"
        case .dealChat(let id, _): return "dealChat.\(id)"
        case .bankerTalk(let id): return "bankerTalk.\(id)"
        case .loanTalk: return "loanTalk"
        }
    }

    var companyID: Int? {
        switch self {
        case .company(let id), .companyAt(let id, _), .companyPart(let id, _, _), .abroad(let id),
             .companyCustomise(let id), .dealerAddons(let id), .companySettings(let id):
            return id
        default: return nil
        }
    }

    func with(company id: Int) -> NavRoute {
        switch self {
        case .companyAt(_, let s): return .companyAt(id, s)
        case .companyPart(_, let s, let p): return .companyPart(id, s, p)
        default: return .company(id)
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
        case "money": openCompany(id, section: .finances)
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
        case "hire": pick = live.min { (a: Company, b: Company) -> Bool in a.staff.count < b.staff.count }
        case "marketing": pick = live.min { (a: Company, b: Company) -> Bool in a.awareness < b.awareness }
        case "money": pick = live.min { (a: Company, b: Company) -> Bool in a.cash < b.cash }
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
