import SwiftUI
import GameCore
import Simulation

struct CompaniesListSummary: ScreenSummary {
    var companies: [CompanyCardSummary]
    var canStart: Bool

    static func make(_ e: GameEngine) -> CompaniesListSummary {
        let rows: [CompanyCardSummary] = e.state.liveCompanies
            .map { (co: Company) -> CompanyCardSummary in HomeSummary.makeCompany(co, e, cards: []) }
            .sorted { (a: CompanyCardSummary, b: CompanyCardSummary) -> Bool in
                if a.attention != b.attention { return a.attention > b.attention }
                return a.id < b.id
            }
        return CompaniesListSummary(companies: rows, canStart: e.canStartCompany)
    }
}

struct CompaniesTabView: View {
    let tab: AppTab
    @Environment(GameStore.self) private var store
    @State private var player = HomeTurnPlayer()
    @State private var barModel = HomeBarModel()

    private var showsDock: Bool {
        guard store.awayReport == nil, let top = store.path(for: tab).last else { return false }
        return top.carriesDayDock
    }

    var body: some View {
        VStack(spacing: 0) {
            NavigationStack(path: Binding(get: { store.path(for: tab) }, set: { store.setPath($0, for: tab) })) {
                CompaniesListScreen()
                    .id(store.rootToken(tab))
                    .toolbar(.hidden, for: .navigationBar)
                    .mbPageUnder(tab)
                    .companyRouteDestinations()
            }
            if showsDock {
                NextDayDock(player: player, model: barModel)
            }
        }
        .animation(MBMotion.resolved(.fade), value: showsDock)
        .dayTurnTracking(player: player, model: barModel)
        .accessibilityIdentifier("companies-tab")
    }
}

struct CompaniesListScreen: View {
    @Environment(GameStore.self) private var store

    var body: some View {
        let s: CompaniesListSummary? = store.summary("companies.list", CompaniesListSummary.make)
        MBScroll {
            if let s {
                if s.companies.isEmpty {
                    StartCompanyCard()
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(s.companies.enumerated()), id: \.element.id) { (index: Int, c: CompanyCardSummary) in
                            if index > 0 {
                                Rectangle().fill(MB.hairFaint).frame(height: MB.Stroke.hair).padding(.leading, MB.Space.xxl + MB.Space.xl)
                            }
                            HomeCompanyRow(summary: c, first: false)
                        }
                    }
                    .padding(.vertical, MB.Space.xs)
                    .mbGlassPanel(radius: MB.Radius.card)
                    if s.canStart {
                        Button("Start a company") { store.push(.newCompany) }
                            .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                            .accessibilityIdentifier("companies-new-company")
                    }
                }
            }
        }
        .mbScreen(title: "Companies", showsBack: false)
    }
}
