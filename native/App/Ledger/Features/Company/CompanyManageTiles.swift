import SwiftUI
import GameCore
import Countries
import Simulation
import Businesses

struct ManageTile: Identifiable, Equatable, Sendable {
    enum Target: Equatable, Sendable {
        case team, sales, stock, customers, work, marketing, growth, services, settings, switchCompany
        case station(StationSummary)
    }

    var id: String
    var icon: MBIcon
    var title: String
    var state: String
    var warning: Bool
    var target: Target

    static func housekeeping(companies: Int) -> [ManageTile] {
        let settings = ManageTile(id: "company-settings", icon: .settings, title: "Settings", state: "Papers, name, look", warning: false, target: .settings)
        guard companies > 1 else { return [settings] }
        return [settings, ManageTile(id: "company-switch", icon: .group, title: "Switch company", state: "\(companies) companies", warning: false, target: .switchCompany)]
    }
}

struct ManageTilesSummary: ScreenSummary {
    var tiles: [ManageTile]

    static func make(_ e: GameEngine, companyID: Int, page held: CompanyDashboardSummary? = nil) -> ManageTilesSummary {
        guard let co = e.state.company(companyID) else { return ManageTilesSummary(tiles: []) }
        let sections: [CompanySection] = CompanyDetailView.availableSections(co, e)
        let page: CompanyDashboardSummary = held ?? CompanyDashboardSummary.make(e, companyID: companyID)
        var out: [ManageTile] = []
        if sections.contains(.staff) { out.append(team(e, co, page)) }
        if sections.contains(.operations) {
            out.append(items(e, co, page))
            if let days = page.stockDays { out.append(stock(days)) }
        }
        out += ManageSummary.make(e, companyID: companyID).stations.map { (st: StationSummary) -> ManageTile in station(st) }
        if sections.contains(.operations) {
            out.append(marketing(e, co))
            out.append(customers(page))
            out.append(growth(e, co))
            out.append(ManageTile(id: "manage-services", icon: .handshake, title: "Jobs and offers", state: "Other players", warning: false, target: .services))
            if sections.contains(.projects) {
                out.append(ManageTile(id: "manage-work", icon: .projects, title: CompanyDetailView.workTitle(co, e), state: "", warning: false, target: .work))
            }
        }
        return ManageTilesSummary(tiles: out + ManageTile.housekeeping(companies: e.state.companies.count))
    }

    private static func team(_ e: GameEngine, _ co: Company, _ page: CompanyDashboardSummary) -> ManageTile {
        let count: Int = e.state.staff(of: co).count
        let trouble: CompanyDashboardSummary.Issue? = page.issues.first { (i: CompanyDashboardSummary.Issue) -> Bool in
            i.target == .tab(.team)
        }
        let people: String = count == 0 ? "No staff" : count == 1 ? "1 person" : "\(count) people"
        let filled: String = page.places.map { (p: StaffingPlan.Places) -> String in CompanyPlaceWords.filled(p) } ?? people
        return ManageTile(id: "company-tab-team", icon: .team, title: "Team", state: trouble?.title ?? filled, warning: trouble != nil, target: .team)
    }

    private static func items(_ e: GameEngine, _ co: Company, _ page: CompanyDashboardSummary) -> ManageTile {
        let count: Int = e.salesItems(companyID: co.id).count
        let venue: Bool = e.tradeInfo(companyID: co.id)?.family == "venue"
        let title: String = venue ? "Menu and prices" : page.sellsServices ? "Services and prices" : "Items and prices"
        return ManageTile(id: "company-tab-sales", icon: .tag, title: title, state: count == 0 ? "Nothing on sale" : count == 1 ? "1 on sale" : "\(count) on sale",
                          warning: count == 0 && co.status == .open, target: .sales)
    }

    private static func stock(_ days: Double) -> ManageTile {
        let state: String = days < 1 ? "Under a day left" : days >= 99 ? "Over 99 days" : "Enough for " + Figures.counted(Int(saturating: days.rounded(.down)), "day", "days")
        return ManageTile(id: "manage-stock", icon: .cart, title: "Stock", state: state, warning: days < 2, target: .stock)
    }

    private static func station(_ st: StationSummary) -> ManageTile {
        let warning: Bool = st.statusState == .bad || st.statusState == .tight
        let state: String = warning || st.lock != nil ? (st.statusText ?? st.detail) : st.detail
        return ManageTile(id: st.id, icon: st.icon, title: st.name, state: state, warning: warning, target: .station(st))
    }

    private static func marketing(_ e: GameEngine, _ co: Company) -> ManageTile {
        let spend: Double = co.value("mkt").object.values.reduce(0) { $0 + $1["b"].double }
        let text: String = spend > 0 ? e.currency(for: co).compact(spend) + " a week" : "No campaign"
        return ManageTile(id: "manage-marketing", icon: .bell, title: "Marketing", state: text, warning: false, target: .marketing)
    }

    private static func growth(_ e: GameEngine, _ co: Company) -> ManageTile {
        let state: String = BrandWords.label(score: e.brandValue(companyID: co.id))
        return ManageTile(id: "manage-growth", icon: .chartUp, title: "Growth", state: state, warning: false, target: .growth)
    }

    private static func customers(_ page: CompanyDashboardSummary) -> ManageTile {
        let state: String = page.rating.map { (r: Double) -> String in r.formatted(.number.precision(.fractionLength(1))) + " of 5" }
            ?? (page.reviews == 0 ? "No reviews yet" : page.reviews.countText("review"))
        return ManageTile(id: "manage-customers", icon: .star, title: "Customers", state: state, warning: false, target: .customers)
    }
}

struct CompanyManageGrid: View {
    var tiles: [ManageTile]
    var open: (ManageTile.Target) -> Void
    @Environment(\.dynamicTypeSize) private var type

    private var columns: [GridItem] {
        let one = GridItem(.flexible(), spacing: MB.Space.gutter, alignment: .top)
        return type.isAccessibilitySize ? [one] : [one, one]
    }

    private static let anchors: [String: CoachStop] = ["company-tab-team": .manageTeam, "company-tab-sales": .managePrices, "manage-customers": .manageCustomers,
                                                       "manage-stock": .manageStock, "manage-suppliers": .manageSuppliers, "manage-marketing": .manageMarketing]

    var body: some View {
        LazyVGrid(columns: columns, spacing: MB.Space.gutter) {
            ForEach(tiles) { (tile: ManageTile) in card(tile) }
        }
        .coachAnchor(.manageGrid)
    }

    private func card(_ tile: ManageTile) -> some View {
        Button {
            MBHaptics.play(.tick)
            open(tile.target)
        } label: {
            CompanyTileFace(icon: tile.icon, title: tile.title, state: tile.state, warning: tile.warning)
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(tile.id)
        .coachAnchor(Self.anchors[tile.id] ?? .manageGrid, enabled: Self.anchors[tile.id] != nil)
    }
}
