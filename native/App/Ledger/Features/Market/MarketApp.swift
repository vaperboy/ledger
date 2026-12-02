import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct MarketApp: View {
    static let introSeenKey = "market.introSeen"

    @Environment(GameStore.self) var store
    @Environment(MBEventCenter.self) private var events
    @State private var tab: MarketUI.Tab = .overview
    @State private var route: MarketRoute?
    @State private var ticker = MarketTickerSummary(items: [])
    @State private var headlines: [MBEvent] = []
    @State private var divert: MBDivertToken?
    @State private var direction: CGFloat = 1
    @State private var exchangeProgress = LevelGates.Progress(fraction: 0, xpToGo: 0)

    var body: some View {
        content
            .mbScreen(title: "Market", subtitle: PhoneApp.market.subtitle, accent: PhoneApp.market.mbAccent, pinned: {
                VStack(spacing: MB.Space.s) {
                    MarketTickerBand(summary: ticker, onTap: tickerTap).equatable()
                    MBSegmented(selection: $tab, items: MarketUI.Tab.allCases, title: { (t: MarketUI.Tab) -> String in t.rawValue },
                                style: .tabs, label: "Market sections",
                                identifier: { (t: MarketUI.Tab) -> String in "market-tab-" + t.rawValue })
                        .padding(.horizontal, MB.Space.page)
                }
            }, trailing: { EmptyView() })
            .navigationDestination(item: $route) { (r: MarketRoute) in MarketDestination(route: r) }
            .task(id: store.revision) {
                guard let e = store.engine else { return }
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
            .onChange(of: tab) { old, new in
                direction = Self.index(new) > Self.index(old) ? 1 : -1
            }
    }

    @ViewBuilder private var content: some View {
        if store.engine == nil {
            MBScroll {
                MBSkeletonCard(kind: .hero)
                MBSkeletonCard(kind: .half)
                MBSkeletonCard(kind: .half)
            }
        } else {
            page(tab)
                .id(tab)
                .transition(.asymmetric(insertion: .offset(x: 12 * direction).combined(with: .opacity), removal: .opacity))
                .animation(MBMotion.enter, value: tab)
        }
    }

    @ViewBuilder private func page(_ t: MarketUI.Tab) -> some View {
        let open: (MarketRoute) -> Void = { (r: MarketRoute) in route = r }
        switch t {
        case .overview: MarketOverviewPage(open: open)
        case .invest: MarketInvestPage(open: open)
        case .exchange: gated { MarketExchangePage(open: open) }
        case .prices: gated { ExchangePriceBoard() }
        case .players: gated { ExchangeLivePage() }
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

    private static func index(_ t: MarketUI.Tab) -> Int { MarketUI.Tab.allCases.firstIndex(of: t) ?? 0 }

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
        tab = .overview
        guard id != 0, store.engine?.state.company(id) != nil else { return }
        Task { @MainActor in route = .company(id) }
    }
}

enum MarketRoute: Hashable, Identifiable {
    case company(Int)
    case position(String)
    case buy(assetID: String?, owner: MarketUI.Owner?)
    case sell(String)
    case country(String)
    case exchange
    case fundManager
    case dataAnalyst
    case stock(String)
    case prices

    var id: String {
        switch self {
        case .company(let id): return "company.\(id)"
        case .position(let id): return "position.\(id)"
        case .buy(let a, let o): return "buy.\(a ?? "").\(o?.id ?? "")"
        case .sell(let id): return "sell.\(id)"
        case .country(let c): return "country.\(c)"
        case .exchange: return "exchange"
        case .fundManager: return "fundManager"
        case .dataAnalyst: return "dataAnalyst"
        case .stock(let id): return "stock.\(id)"
        case .prices: return "prices"
        }
    }
}

struct MarketDestination: View {
    var route: MarketRoute

    var body: some View {
        Group {
            switch route {
            case .company(let id): CompanyInMarketPage(companyID: id)
            case .position(let id): PositionPage(positionID: id)
            case .buy(let a, let o): MarketTradeFlow(side: .buy, assetID: a, owner: o, positionID: nil)
            case .sell(let id): MarketTradeFlow(side: .sell, assetID: nil, owner: nil, positionID: id)
            case .country(let c): CountryPage(countryCode: c)
            case .exchange: ExchangeDestination()
            case .fundManager: FundManagerPage()
            case .prices: ExchangePriceBoard().mbScreen(title: "Prices", subtitle: "Market", accent: PhoneApp.market.mbAccent)
            case .stock(let id): MarketStockPage(instrumentID: id)
            case .dataAnalyst:
                ScrollScreen(spacing: Theme.Space.l, top: Theme.Space.s) { DataAnalystCard() }
                    .appScreen(title: "Data analyst", subtitle: "Market")
            }
        }
        .id(route)
    }
}

private struct ExchangeDestination: View {
    @State private var route: MarketRoute?

    var body: some View {
        MarketExchangePage(open: { (r: MarketRoute) in route = r })
            .appScreen(title: "Exchange", subtitle: "Market")
            .navigationDestination(item: $route) { (r: MarketRoute) in MarketDestination(route: r) }
    }
}

private struct FundManagerPage: View {
    @Environment(GameStore.self) var store
    var body: some View {
        MBScroll {
            if let e = store.engine { FundManagerCard(engine: e) }
        }
        .mbScreen(title: "Fund manager", subtitle: "Market \u{00B7} Invest", accent: PhoneApp.market.mbAccent)
    }
}
