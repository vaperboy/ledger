import SwiftUI
import GameCore
import Countries
import Businesses
import Finance
import Events
import Simulation

enum MarketUnits {
    static func text(_ u: Double) -> String {
        u >= 100 ? NumberStyle.home.number(u, decimals: 0) : (u >= 1 ? NumberStyle.home.number(u, decimals: 2) : NumberStyle.home.number(u, decimals: 4))
    }
}

extension MarketUI.AssetClass {
    var mbIcon: MBIcon {
        switch self {
        case .crypto: return .diamond
        case .fund: return .chartUp
        case .deposit: return .bank
        case .startup: return .rocket
        case .groupStake, .partnership, .privateEquity: return .group
        case .managed: return .person
        }
    }
}

struct ClassSlice: Equatable, Sendable, Identifiable {
    var assetClass: MarketUI.AssetClass
    var icon: MBIcon
    var value: Double
    var fraction: Double
    var id: String { assetClass.rawValue }
}

struct StakeOffer: Equatable, Sendable {
    var id: Int
    var target: String
    var seller: String
    var sellerCompany: String
    var pct: Int
    var price: Double
    var yearlyProfitShare: Double
    var expiresWeek: Int
    var weeksLeft: Int
    var countered: Bool
    var own: Double
    var borrow: Double
    var ratesWarning: Bool
}

struct FundOfferLine: Equatable, Sendable, Identifiable {
    var id: String
    var name: String
    var subtitle: String
    var minimum: Double
}

struct InvestSummary: ScreenSummary {
    var value: Double
    var pnl: Double
    var pnlShare: Double?
    var history: [Double]
    var classes: [ClassSlice]
    var positions: [MarketUI.Position]
    var fundManagerName: String?
    var fundManagerMandate: String
    var bigMeetingOffer: StakeOffer?
    var offers: [FundOfferLine]

    static func make(_ e: GameEngine) -> InvestSummary {
        let p: MarketUI.Portfolio = MarketData.portfolio(e)
        let total: Double = max(1, p.positions.reduce(0) { $0 + $1.value })
        var sums: [MarketUI.AssetClass: Double] = [:]
        for pos in p.positions { sums[pos.assetClass, default: 0] += pos.value }
        let classes: [ClassSlice] = sums.map { ClassSlice(assetClass: $0.key, icon: $0.key.mbIcon, value: $0.value, fraction: $0.value / total) }
            .sorted { $0.value > $1.value }
        let stake: StakeOffer? = e.bigMeetingOffer.map { o in
            let fin = e.bigMeetingFinancing(price: o.price)
            return StakeOffer(id: o.id, target: o.target, seller: o.seller, sellerCompany: o.sellerCompany, pct: o.pct, price: o.price,
                              yearlyProfitShare: o.yearlyProfitShare, expiresWeek: o.expiresWeek, weeksLeft: max(0, o.expiresWeek - e.state.week),
                              countered: o.countered, own: fin.own, borrow: fin.borrow, ratesWarning: e.bigMeetingRatesWarning())
        }
        let offers: [FundOfferLine] = e.privateEquityOffersOnTable.map {
            FundOfferLine(id: $0.id, name: $0.name, subtitle: "\(PrivateEquity.styles[$0.style]?.name ?? $0.style) \u{00B7} \($0.trackRecord)", minimum: $0.minimum)
        }
        return InvestSummary(value: p.value, pnl: p.pnl, pnlShare: p.pnlShare, history: Array(p.history.suffix(52)), classes: classes,
                             positions: p.positions, fundManagerName: e.fundManager?.name,
                             fundManagerMandate: e.fundManager.map { "\($0.mandate.title) mandate" } ?? "", bigMeetingOffer: stake, offers: offers)
    }
}

struct MarketInvestPage: View {
    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online
    var open: (MarketRoute) -> Void
    @State private var ticket: MarketOrderKind?

    var body: some View {
        if let e = store.engine, let s = store.summary("market.invest", { InvestSummary.make($0) }) {
            let cur: Currency = e.homeCurrency
            MBScroll {
                hero(s, cur)
                if !s.positions.isEmpty { positions(s, cur) }
                InvestOffersSection(summary: s, ticket: $ticket)
                PartnerSharesSection(part: .holdings)
                fundManager(s)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                Button("Buy") { ticket = .buyAsset(assetID: nil) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .accessibilityIdentifier("invest-buy")
                    .padding(.horizontal, MB.Space.page)
                    .padding(.vertical, MB.Space.s)
                    .background(LinearGradient(colors: [MB.ground.opacity(0), MB.ground], startPoint: .top, endPoint: .bottom))
            }
            .mbSheet(item: $ticket, detent: .full) { (k: MarketOrderKind) in MarketOrderTicket(kind: k).environment(store) }
            .task { await PartnerSharesModel.shared.refresh(online) }
        }
    }

    @ViewBuilder private func hero(_ s: InvestSummary, _ cur: Currency) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            if s.positions.isEmpty {
                MBEmptyState(drawing: .emptyPortfolio, title: "You hold no shares or funds yet. Pick one under Overview to invest.")
                    .mbCard()
                    .accessibilityIdentifier("empty-portfolio")
            } else {
                MBHeroFigure(label: "Portfolio", amount: s.value, currency: cur, unit: cur.country.currencyCode, delta: s.pnl, deltaCaption: "since bought")
                if s.history.count >= 2 {
                    MBGlowChart(points: s.history, range: .year, labels: [], valueLabels: [])
                        .frame(height: MBGlowChart.height)
                }
                MarketAllocationBar(lines: s.classes.map { (c: ClassSlice) -> PositionLine in
                    PositionLine(id: c.id, name: c.assetClass.word, shares: 0, value: c.value, cost: 0, result: 0, fraction: c.fraction)
                })
            }
        }
        .mbCard()
        .accessibilityIdentifier("invest-vault")
    }

    private func positions(_ s: InvestSummary, _ cur: Currency) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Positions").mbText(.cardTitle, color: MB.ink)
            LazyVStack(spacing: 0) {
                ForEach(s.positions) { (p: MarketUI.Position) in
                    Button { open(.position(p.id)) } label: { positionRow(p, cur) }
                        .buttonStyle(MBPressStyle())
                        .accessibilityIdentifier("invest-position-\(p.id)")
                }
            }
        }
    }

    private func positionRow(_ p: MarketUI.Position, _ cur: Currency) -> some View {
        var sub: [String] = []
        if p.ownerName != "You" { sub.append(p.ownerName) }
        if let u = p.units { sub.append(MarketUnits.text(u) + " units") } else { sub.append(p.assetClass.word) }
        if p.costKnown { sub.append("paid " + cur.short(p.cost)) }
        return MBRow(title: p.name, subtitle: sub.joined(separator: " \u{00B7} "), leading: {
            MBIconView(p.assetClass.mbIcon, size: MB.Icon.m, color: MB.inkSoft)
                .frame(width: 36, height: 36)
                .mbWell(radius: 18)
        }, trailing: {
            VStack(alignment: .trailing, spacing: MB.Space.xxs) {
                MBRollingFigure(value: p.value, currency: cur, role: .rowFigure)
                if let s = p.pnlShare {
                    MBPill(text: MarketFormat.percent(s), direction: p.pnl > 0 ? .up : p.pnl < 0 ? .down : .flat)
                }
            }
        })
    }

    private func fundManager(_ s: InvestSummary) -> some View {
        Button { open(.fundManager) } label: {
            MBRow(title: s.fundManagerName ?? "Fund manager", subtitle: s.fundManagerMandate.isEmpty ? nil : s.fundManagerMandate, chevron: true, leading: {
                MBIconView(.person, size: MB.Icon.m, color: MB.inkSoft)
            }, trailing: {
                if s.fundManagerName == nil { Text("Hire").mbText(.caption, color: MB.brass) }
            })
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier("invest-fund-manager")
    }
}

struct PositionSummary: ScreenSummary {
    var position: MarketUI.Position?

    static func make(_ e: GameEngine, id: String) -> PositionSummary {
        PositionSummary(position: MarketData.position(e, id: id))
    }
}

struct PositionPage: View {
    @Environment(GameStore.self) var store
    var positionID: String
    @State private var next: MarketRoute?
    @State private var ticket: MarketOrderKind?

    var body: some View {
        Group {
            if let e = store.engine, let p = store.summary("market.position." + positionID, { PositionSummary.make($0, id: positionID) })?.position {
                let cur: Currency = e.homeCurrency
                MBScroll {
                    hero(p, cur)
                    figures(p, cur)
                    notes(p)
                }
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    actions(p)
                        .padding(.horizontal, MB.Space.page)
                        .padding(.vertical, MB.Space.s)
                        .background(LinearGradient(colors: [MB.ground.opacity(0), MB.ground], startPoint: .top, endPoint: .bottom))
                }
                .mbScreen(title: p.name, subtitle: p.assetClass.word, accent: PhoneApp.market.mbAccent)
                .navigationDestination(item: $next) { (r: MarketRoute) in MarketDestination(route: r) }
                .mbSheet(item: $ticket, detent: .full) { (k: MarketOrderKind) in MarketOrderTicket(kind: k).environment(store) }
            } else {
                MBEmptyState.nothingFound(title: "Nothing held here any more.")
                    .mbScreen(title: "Position", subtitle: "Market", accent: PhoneApp.market.mbAccent)
            }
        }
    }

    private func hero(_ p: MarketUI.Position, _ cur: Currency) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            MBHeroFigure(label: "Value", amount: p.value, currency: cur, unit: cur.country.currencyCode, delta: p.pnlShare == nil ? nil : p.pnl, deltaCaption: "since bought")
            if p.history.count >= 2 {
                MBGlowChart(points: p.history, range: .year, labels: [], valueLabels: [],
                            reference: p.costKnown && (p.units ?? 0) > 0 ? p.cost / (p.units ?? 1) : nil, referenceLabel: "Paid")
                    .frame(height: MBGlowChart.height)
            }
        }
        .mbCard()
        .accessibilityIdentifier("position-hero")
    }

    private func figures(_ p: MarketUI.Position, _ cur: Currency) -> some View {
        var items: [(String, String)] = []
        if let u = p.units, u > 0 {
            items.append(("Units", MarketUnits.text(u)))
            items.append(("Price now", cur.display(p.value / u)))
            if p.costKnown { items.append(("Paid per unit", cur.display(p.cost / u))) }
        } else {
            items.append(("Kind", p.assetClass.word))
            if !p.symbol.isEmpty { items.append((p.assetClass == .startup ? "Stage" : "Detail", p.symbol)) }
        }
        if p.costKnown { items.append(("You paid", cur.short(p.cost))) }
        items.append(("Held by", p.ownerName))
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: MB.Space.s), count: 3), spacing: MB.Space.s) {
            ForEach(Array(items.enumerated()), id: \.offset) { item in
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(item.element.0).mbText(.caption, color: MB.inkSoft)
                    Text(item.element.1).mbText(.cardFigure, color: MB.ink).lineLimit(1).minimumScaleFactor(0.6)
                }
                .padding(MB.Space.m)
                .frame(maxWidth: .infinity, alignment: .leading)
                .mbWell()
            }
        }
    }

    @ViewBuilder private func notes(_ p: MarketUI.Position) -> some View {
        switch p.assetClass {
        case .crypto:
            MBStatusPill(text: "Very volatile", state: .tight).frame(maxWidth: .infinity, alignment: .leading)
        case .startup:
            Button { store.selectTab(.projects) } label: {
                MBRow(title: "Sold under Startups, in Your shares", chevron: true)
            }
            .buttonStyle(MBPressStyle())
        case .privateEquity:
            Text("Sells whole, at a discount").mbText(.caption, color: MB.inkSoft).frame(maxWidth: .infinity, alignment: .leading)
        case .fund, .deposit, .groupStake, .partnership, .managed:
            if let n = p.sellNote {
                Text(n).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    @ViewBuilder private func actions(_ p: MarketUI.Position) -> some View {
        VStack(spacing: MB.Space.s) {
            if p.assetClass == .managed {
                Button("Manage") { next = .fundManager }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .accessibilityIdentifier("position-manage")
            } else if p.sellable, p.assetClass == .privateEquity, let id = Int(p.id.split(separator: ":").last ?? "") {
                Button("Sell") { ticket = .fundSale(fundID: id) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .accessibilityIdentifier("position-sell")
            } else if p.sellable {
                Button("Sell") { ticket = .sellPosition(positionID: p.id) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .accessibilityIdentifier("position-sell")
            }
            if let a = p.assetID {
                Button("Buy more") { ticket = .buyAsset(assetID: a) }
                    .buttonStyle(MBQuietButtonStyle())
                    .accessibilityIdentifier("position-buy-more")
            }
        }
    }
}
