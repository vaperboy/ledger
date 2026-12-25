import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct MarketApp: View {
    static let introSeenKey = "market.introSeen"

    @Environment(GameStore.self) var store
    @Environment(\.mbTabActive) private var tabActive
    @Environment(MBEventCenter.self) private var events
    @DayKept("invest.tab") private var tab: MarketUI.Tab = .invest
    @State private var route: MarketRoute?
    @State private var live = ExchangeLiveModel()
    @State private var ticker = MarketTickerSummary(items: [])
    @State private var headlines: [MBEvent] = []
    @State private var divert: MBDivertToken?
    @State private var exchangeProgress = LevelGates.Progress(fraction: 0, xpToGo: 0)

    var body: some View {
        content
            .mbScreen(title: "Invest", accent: PhoneApp.market.mbAccent, pinned: {
                VStack(spacing: MB.Space.s) {
                    InvestTabs(selection: $tab)
                    MarketTickerBand(summary: ticker, onTap: tickerTap).equatable()
                }
            }, trailing: { EmptyView() })
            .navigationDestination(item: $route) { (r: MarketRoute) in
                MarketDestination(route: r, live: live, replace: { (next: MarketRoute) in route = next })
            }
            .task(id: tabActive ? store.revision : -1) {
                guard tabActive, let e = store.engine else { return }
                ticker = MarketTickerSummary.make(e, exchangeOpen: store.levelOpen(.exchange)).adding(headlines)
                exchangeProgress = LevelGates.progress(.exchange, e.state)
            }
            .onAppear {
                take()
                divert = events.divert(.rival) { (ev: MBEvent) in
                    headlines.insert(ev, at: 0)
                    if headlines.count > 2 { headlines.removeLast() }
                    ticker = ticker.adding(headlines)
                }
            }
            .onDisappear {
                divert?.cancel()
                divert = nil
            }
            .onChange(of: store.appRequest) { _, _ in take() }
    }

    @ViewBuilder private var content: some View {
        if store.engine == nil {
            MBScroll {
                MBSkeletonCard(kind: .hero)
                MBSkeletonCard(kind: .half)
                MBSkeletonCard(kind: .half)
            }
        } else {
            MBPager(items: MarketUI.Tab.allCases, selection: $tab) { (t: MarketUI.Tab) in page(t) }
        }
    }

    @ViewBuilder private func page(_ t: MarketUI.Tab) -> some View {
        let open: (MarketRoute) -> Void = { (r: MarketRoute) in route = r }
        switch t {
        case .overview: MarketOverviewPage(open: open)
        case .invest: MarketInvestPage(open: open)
        case .exchange: gated { MarketExchangePage(open: open) }
        case .prices: gated { ExchangePriceBoard() }
        case .players: gated { ExchangeLivePage(model: live, open: open) }
        case .orders: gated { MarketOrdersPage(live: live) }
        }
    }

    @ViewBuilder private func gated<Open: View>(@ViewBuilder _ open: () -> Open) -> some View {
        if store.levelOpen(.exchange) {
            open()
        } else {
            MBScroll {
                MBLockedCard(title: LevelGates.title(.exchange), requirement: LevelGates.lockLine(.exchange), progress: exchangeProgress.fraction)
                Text("\(exchangeProgress.xpToGo) XP to go").mbText(.caption, color: MB.inkSoft)
            }
        }
    }

    private func tickerTap(_ id: String) {
        if id == "power" || id.hasPrefix("com:") {
            withAnimation(MBMotion.enter) { tab = .prices }
        } else if store.engine?.exchangeMarket.contains(where: { $0.id == id }) == true {
            route = .stock(id)
        }
    }

    private func take() {
        if let t = store.takeMarketTabRequest() { tab = t; return }
        guard let id = store.takeMarketRequest() else { return }
        guard id != 0, store.engine?.state.company(id) != nil else {
            tab = .invest
            return
        }
        tab = .overview
        Task { @MainActor in route = .company(id) }
    }
}

enum MarketRoute: Hashable, Identifiable {
    case company(Int)
    case position(String)
    case country(String)
    case fundManager
    case dataAnalyst
    case stock(String)
    case prices
    case venture(Int)
    case pitch(Int)
    case order(MarketOrderKind)
    case trade(String, ExchangeSide)
    case sellPick
    case listShares(Int)
    case pitchNew
    case partner(PartnerSheet)

    var id: String {
        switch self {
        case .company(let id): return "company.\(id)"
        case .position(let id): return "position.\(id)"
        case .country(let c): return "country.\(c)"
        case .fundManager: return "fundManager"
        case .dataAnalyst: return "dataAnalyst"
        case .stock(let id): return "stock.\(id)"
        case .prices: return "prices"
        case .venture(let id): return "venture.\(id)"
        case .pitch(let id): return "pitch.\(id)"
        case .order(let kind): return "order." + kind.id
        case .trade(let id, let side): return "trade.\(id).\(side.rawValue)"
        case .sellPick: return "sellPick"
        case .listShares(let id): return "list.\(id)"
        case .pitchNew: return "pitchNew"
        case .partner(let s): return "partner." + s.id
        }
    }
}

struct MarketDestination: View {
    @Environment(GameStore.self) var store
    var route: MarketRoute
    var live: ExchangeLiveModel? = nil
    var replace: (MarketRoute) -> Void = { (_: MarketRoute) in }

    var body: some View {
        Group {
            switch route {
            case .company(let id): CompanyInMarketPage(companyID: id)
            case .position(let id): PositionPage(positionID: id)
            case .country(let c): CountryPage(countryCode: c)
            case .fundManager: FundManagerPage()
            case .prices: ExchangePriceBoard().mbScreen(title: "Prices", accent: PhoneApp.market.mbAccent)
            case .stock(let id): MarketStockPage(instrumentID: id)
            case .venture(let id): VenturePageView(ventureID: id)
            case .pitch(let id): PitchPageView(pitchID: id)
            case .order(let kind):
                if case .live = kind, let live {
                    MarketLiveTask(live: live) {
                        MarketTaskPage(title: kind.title) { MarketOrderTicket(kind: kind, live: live) }
                    }
                } else {
                    MarketTaskPage(title: kind.title) { MarketOrderTicket(kind: kind) }
                }
            case .trade(let id, let side):
                MarketTaskPage(title: MarketOrderKind.exchange(instrumentID: id).title) { MarketOrderTicket(kind: .exchange(instrumentID: id), side: side) }
            case .sellPick:
                MarketTaskPage(title: "What to sell") { MarketSellPick() }
            case .listShares(let id):
                if let company = store.engine?.state.company(id), let live {
                    MarketTaskPage(title: "List " + company.name) { ExchangeListingSheet(company: company, live: live) }
                }
            case .pitchNew:
                PitchNewPage(open: replace)
            case .partner(let s):
                PartnerDetailPage(sheet: s)
            case .dataAnalyst:
                MBScroll { DataAnalystCard() }
                    .mbScreen(title: "Data analyst", accent: PhoneApp.market.mbAccent)
            }
        }
        .id(route)
        .mbPhoneStyle(PhoneApp.market.look)
    }
}

private struct PitchNewPage: View {
    var open: (MarketRoute) -> Void
    @State private var trade: PitchTradeOption?
    @Environment(\.mbTabActive) private var tabActive

    var body: some View {
        MBTaskPage(title: "Pitch a venture") { PitchBuilderSheet(open: open, done: {}, trade: $trade) }
            .mbBack(trade == nil ? nil : { trade = nil })
            .swipeBackEnabled(canStep: { tabActive && trade != nil }, step: { trade = nil })
    }
}

private struct MarketTaskPage<Content: View>: View {
    @Environment(\.dismiss) private var dismiss
    var title: String
    @ViewBuilder var content: Content

    var body: some View {
        MBTaskPage(title: title) { content }
            .environment(\.popupClose, { dismiss() })
    }
}

private struct MarketLiveTask<Content: View>: View {
    @ObservedObject var live: ExchangeLiveModel
    @ViewBuilder var content: () -> Content
    @Environment(\.mbTabActive) private var tabActive

    var body: some View {
        content()
            .task(id: tabActive) {
                while tabActive && !Task.isCancelled {
                    await live.refresh()
                    try? await Task.sleep(nanoseconds: 15_000_000_000)
                }
            }
            .mbLive(topics: [.exchange], screen: .marketOrExchange) { await live.refresh() }
    }
}

private struct FundManagerPage: View {
    @Environment(GameStore.self) var store
    var body: some View {
        MBScroll {
            if let e = store.engine { FundManagerCard(engine: e) }
        }
        .mbScreen(title: "Fund manager", accent: PhoneApp.market.mbAccent)
    }
}
