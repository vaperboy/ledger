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
        case .partnership, .privateEquity: return .group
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
    var historyWeeks: [Int]
    var week: Int
    var day: Int
    var weekChange: Double
    var cash: Double
    var todayChange: Double
    var starter: MarketUI.Asset?

    var sellable: [MarketUI.Position] { InvestFigures.sellable(positions) }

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
        return InvestSummary(value: p.value, pnl: p.pnl, pnlShare: p.pnlShare, history: p.history, classes: classes,
                             positions: p.positions, fundManagerName: e.fundManager?.name,
                             fundManagerMandate: e.fundManager.map { "\($0.mandate.title) mandate" } ?? "", bigMeetingOffer: stake, offers: offers,
                             historyWeeks: InvestChart.weeks(e.state), week: e.state.week, day: e.state.day,
                             weekChange: p.weekMove ?? 0, cash: MarketData.owners(e).first?.cash ?? 0,
                             todayChange: p.pnlToday,
                             starter: p.positions.isEmpty ? MarketData.assets(e).first { (a: MarketUI.Asset) -> Bool in a.kind == .indexFund } : nil)
    }
}

enum InvestChart {
    static func weeks(_ s: GameState) -> [Int] { (s.rest["pfH"]?.array ?? []).map { (v: JSONValue) -> Int in v["w"].int } }

    static func dates(_ weeks: [Int], now: Int) -> [String] {
        weeks.map { (w: Int) -> String in
            if w == now { return "Now" }
            let d = GameCalendar.date(week: w)
            return "\(d.day) \(GameCalendar.monthNames[d.month]) \(d.year)"
        }
    }

    static func axis(_ weeks: [Int], now: Int) -> [String] {
        guard let first = weeks.first, let last = weeks.last, weeks.count >= 2 else { return [] }
        let month: (Int) -> String = { (w: Int) -> String in GameCalendar.monthNames[GameCalendar.date(week: w).month] }
        let end: String = last == now ? "Now" : month(last)
        return weeks.count < 3 ? [month(first), end] : [month(first), month(weeks[weeks.count / 2]), end]
    }
}

enum InvestFigures {
    static func weekShare(change: Double, value: Double) -> Double? {
        let before: Double = value - change
        return before > 0.5 ? change / before : nil
    }

    static func sellable(_ positions: [MarketUI.Position]) -> [MarketUI.Position] {
        positions.filter { (p: MarketUI.Position) -> Bool in p.sellable && p.assetClass != .managed }
    }

    static func sellKind(_ p: MarketUI.Position) -> MarketOrderKind {
        if p.assetClass == .privateEquity, let id = Int(p.id.split(separator: ":").last ?? "") { return .fundSale(fundID: id) }
        return .sellPosition(positionID: p.id)
    }
}

struct MarketInvestPage: View {
    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.mbPalette) private var palette
    @Environment(\.mbAccent) private var accent
    var open: (MarketRoute) -> Void
    @State private var ticket: MarketOrderKind?
    @State private var selling = false
    @State private var picked: Int?
    @State private var range: MarketRange = .year

    var body: some View {
        if let e = store.engine, let s = store.summary("market.invest", { InvestSummary.make($0) }) {
            let cur: Currency = e.homeCurrency
            MBScroll {
                top(s, cur)
                if !s.positions.isEmpty {
                    holdings(s, cur)
                    figures(s, cur)
                    spread(s)
                }
                InvestOffersSection(summary: s, ticket: $ticket)
                PartnerSharesSection(part: .holdings)
                fundManager(s)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { trade(s) }
            .mbSheet(item: $ticket, detent: .full) { (k: MarketOrderKind) in MarketOrderTicket(kind: k).environment(store) }
            .mbSheet(isPresented: $selling, title: "What to sell", detent: .fit) { sellList(s, cur) }
            .task { await PartnerSharesModel.shared.refresh(online) }
        }
    }

    @ViewBuilder private func top(_ s: InvestSummary, _ cur: Currency) -> some View {
        if s.positions.isEmpty {
            firstStep(s, cur)
        } else {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                headline(s, cur)
                chart(s, cur)
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("invest-vault")
        }
    }

    private func shown(_ s: InvestSummary) -> (values: [Double], weeks: [Int]) {
        let count: Int = range.points ?? s.history.count
        return (Array(s.history.suffix(count)), Array(s.historyWeeks.suffix(count)))
    }

    private func headline(_ s: InvestSummary, _ cur: Currency) -> some View {
        let part: (values: [Double], weeks: [Int]) = shown(s)
        let dates: [String] = InvestChart.dates(part.weeks, now: s.week)
        let at: Int? = picked.flatMap { (i: Int) -> Int? in part.values.indices.contains(i) && dates.indices.contains(i) ? i : nil }
        var change: String? = nil
        var detail: String? = nil
        if at == nil {
            change = InvestFigures.weekShare(change: s.todayChange, value: s.value).map { (share: Double) -> String in MarketFormat.percent(share) + " today" }
            detail = s.pnlShare.map { (share: Double) -> String in cur.change(s.pnl, compact: false) + " (" + MarketFormat.percent(share) + ") since bought" }
        }
        return MarketValueRow(label: at.map { (i: Int) -> String in dates[i] } ?? "Portfolio", change: change, trend: s.todayChange, detail: detail, detailTrend: s.pnl) {
            ZStack(alignment: .leading) {
                MBMoney(amount: s.value, currency: cur, role: .dashFigure, countsUp: true).opacity(at == nil ? 1 : 0)
                if let at { MBMoney(amount: part.values[at], currency: cur, role: .dashFigure) }
            }
        }
        .accessibilityIdentifier("invest-value")
    }

    @ViewBuilder private func chart(_ s: InvestSummary, _ cur: Currency) -> some View {
        if s.history.count >= 2 {
            let part: (values: [Double], weeks: [Int]) = shown(s)
            let dates: [String] = InvestChart.dates(part.weeks, now: s.week)
            VStack(spacing: MB.Space.s) {
                MarketCandles(points: part.values, labels: InvestChart.axis(part.weeks, now: s.week),
                              pointTexts: zip(dates, part.values).map { (p: (String, Double)) -> String in "\(p.0), \(cur.amount(p.1))" },
                              title: "Portfolio chart", selection: $picked)
                    .id(range)
                    .accessibilityIdentifier("invest-chart")
                MarketRangeBar(selection: $range)
                    .onChange(of: range) { _, _ in picked = nil }
            }
        }
    }

    @ViewBuilder private func firstStep(_ s: InvestSummary, _ cur: Currency) -> some View {
        if let a = s.starter {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                MarketValueRow(label: a.name, change: MarketFormat.percent(a.weekChange) + " this week", trend: a.weekChange, detail: nil, detailTrend: 0) {
                    MBMoney(amount: a.price, currency: cur, role: .dashFigure)
                }
                if a.history.count >= 2 {
                    MarketCandles(points: a.history, title: a.name + " price chart")
                        .accessibilityIdentifier("invest-market-chart")
                }
                Text("You own nothing yet. Your cash to invest is \(cur.compact(s.cash)).")
                    .mbText(.caption, color: MB.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Buy your first investment") { ticket = .buyAsset(assetID: a.id) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                    .accessibilityIdentifier("invest-first-buy")
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("empty-portfolio")
        } else {
            MBEmptyState(drawing: .emptyPortfolio, title: "Tap Buy to invest.")
                .mbCard()
                .accessibilityIdentifier("empty-portfolio")
        }
    }

    private var buyButton: some View {
        Button("Buy") { ticket = .buyAsset(assetID: nil) }
            .buttonStyle(MBPrimaryButtonStyle(size: .large))
            .accessibilityIdentifier("invest-buy")
    }

    private func trade(_ s: InvestSummary) -> some View {
        let choices: [MarketUI.Position] = s.sellable
        return HStack(spacing: MB.Space.m) {
            buyButton
            if !s.positions.isEmpty {
                Button("Sell") {
                    if choices.count == 1 { ticket = InvestFigures.sellKind(choices[0]) } else { selling = true }
                }
                .buttonStyle(MBSecondaryButtonStyle(size: .large))
                .disabled(choices.isEmpty)
                .accessibilityIdentifier("invest-sell")
            }
        }
        .padding(.horizontal, MB.Space.page)
        .padding(.vertical, MB.Space.s)
        .background(palette.ground)
    }

    private func sellList(_ s: InvestSummary, _ cur: Currency) -> some View {
        MBRowStack {
            ForEach(s.sellable) { (p: MarketUI.Position) in
                Button {
                    MBHaptics.play(.select)
                    selling = false
                    ticket = InvestFigures.sellKind(p)
                } label: {
                    MBRow(title: p.name, subtitle: p.assetClass.word, chevron: true, leading: { MBIconWell(icon: p.assetClass.mbIcon) },
                          trailing: { MBMoney(amount: p.value, currency: cur, role: .rowFigure) })
                }
                .buttonStyle(MBRowButtonStyle())
                .accessibilityIdentifier("invest-sell-pick-\(p.id)")
            }
        }
    }

    private func figures(_ s: InvestSummary, _ cur: Currency) -> some View {
        let share: String = InvestFigures.weekShare(change: s.weekChange, value: s.value).map { MarketFormat.percent($0) } ?? ""
        let tint: Color = abs(s.weekChange) < 0.5 ? MB.ink : MB.change(s.weekChange)
        return MBFigureGrid(items: [
            MBFigureItem(label: "This week", value: cur.change(s.weekChange, compact: true), note: share, tint: tint),
            MBFigureItem(label: "Cash to invest", value: cur.compact(s.cash)),
            MBFigureItem(label: "Next close", value: s.day <= 4 ? MarketBoardWords.weekdays[s.day] : "Monday")
        ])
        .mbCard()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("invest-figures")
    }

    private func spread(_ s: InvestSummary) -> some View {
        let lines: [PositionLine] = s.classes.map { (c: ClassSlice) -> PositionLine in
            PositionLine(id: c.id, name: c.assetClass.word, shares: 0, value: c.value, cost: 0, result: 0, fraction: c.fraction)
        }
        let columns: [GridItem] = Array(repeating: GridItem(.flexible(), spacing: MB.Space.page, alignment: .leading), count: type.isAccessibilitySize ? 1 : 2)
        return InvestSection("How it is spread") {
            MarketAllocationBar(lines: lines)
            LazyVGrid(columns: columns, alignment: .leading, spacing: MB.Space.s) {
                ForEach(Array(lines.enumerated()), id: \.element.id) { (pair: (offset: Int, element: PositionLine)) in
                    HStack(spacing: MB.Space.s) {
                        Circle().fill(MarketAllocationBar.color(pair.offset, palette: palette, accent: accent)).frame(width: MB.Space.s, height: MB.Space.s)
                        Text(pair.element.name).mbText(.caption)
                        Spacer(minLength: MB.Space.s)
                        Text(Figures.percent(pair.element.fraction, decimals: 0)).mbText(.caption, color: MB.inkSoft)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    private func holdings(_ s: InvestSummary, _ cur: Currency) -> some View {
        InvestSection(title: "Holdings", trailing: { Text("\(s.positions.count)").mbText(.caption, color: MB.inkSoft) }) {
            VStack(spacing: 0) {
                ForEach(s.positions) { (p: MarketUI.Position) in
                    Button { open(.position(p.id)) } label: { MarketHoldingRow(position: p, detail: detail(p, cur), currency: cur) }
                        .buttonStyle(MBRowButtonStyle())
                        .accessibilityIdentifier("invest-position-\(p.id)")
                }
            }
        }
    }

    private func detail(_ p: MarketUI.Position, _ cur: Currency) -> String {
        var sub: [String] = []
        if p.ownerName != "You" { sub.append(p.ownerName) }
        if let u = p.units { sub.append(MarketUnits.text(u) + " units") } else { sub.append(p.assetClass.word) }
        if p.costKnown { sub.append("paid " + cur.compact(p.cost)) }
        return sub.joined(separator: " \u{00B7} ")
    }

    private func fundManager(_ s: InvestSummary) -> some View {
        VStack(spacing: 0) {
            MBHairline()
            Button { open(.fundManager) } label: {
                MBRow(title: s.fundManagerName ?? "Fund manager", subtitle: s.fundManagerMandate.isEmpty ? nil : s.fundManagerMandate, chevron: true, leading: {
                    MBIconWell(icon: .person)
                }, trailing: {
                    if s.fundManagerName == nil { Text("Hire").mbText(.caption, color: MB.brass) }
                })
            }
            .buttonStyle(MBRowButtonStyle())
            .accessibilityIdentifier("invest-fund-manager")
            MBHairline()
        }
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
    @Environment(\.mbPalette) private var palette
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
                        .background(LinearGradient(colors: [palette.ground.opacity(0), palette.ground], startPoint: .top, endPoint: .bottom))
                }
                .mbScreen(title: p.name, subtitle: p.assetClass.word, accent: PhoneApp.market.mbAccent)
                .navigationDestination(item: $next) { (r: MarketRoute) in MarketDestination(route: r) }
                .mbSheet(item: $ticket, detent: .full) { (k: MarketOrderKind) in MarketOrderTicket(kind: k).environment(store) }
            } else {
                MBEmptyState.nothingFound(title: "Nothing held here any more.")
                    .mbScreen(title: "Position", accent: PhoneApp.market.mbAccent)
            }
        }
    }

    private func hero(_ p: MarketUI.Position, _ cur: Currency) -> some View {
        let detail: String? = p.pnlShare.map { (share: Double) -> String in cur.change(p.pnl, compact: false) + " (" + MarketFormat.percent(share) + ") since bought" }
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            MarketValueRow(label: "Value", change: nil, trend: 0, detail: detail, detailTrend: p.pnl) {
                MBMoney(amount: p.value, currency: cur, role: .dashFigure, countsUp: true)
            }
            if p.history.count >= 2 {
                MarketCandles(points: Array(p.history.suffix(52)),
                              reference: p.costKnown && (p.units ?? 0) > 0 ? p.cost / (p.units ?? 1) : nil, referenceLabel: "Paid", title: "Price chart")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("position-hero")
    }

    private func figures(_ p: MarketUI.Position, _ cur: Currency) -> some View {
        var items: [MBFigureItem] = []
        if let u = p.units, u > 0 {
            items.append(MBFigureItem(label: "Units", value: MarketUnits.text(u)))
            items.append(MBFigureItem(label: "Price now", value: cur.amount(p.value / u)))
            if p.costKnown { items.append(MBFigureItem(label: "Paid per unit", value: cur.amount(p.cost / u))) }
        } else {
            items.append(MBFigureItem(label: "Kind", value: p.assetClass.word))
            if !p.symbol.isEmpty { items.append(MBFigureItem(label: "Detail", value: p.symbol)) }
        }
        if p.costKnown { items.append(MBFigureItem(label: "You paid", value: cur.compact(p.cost))) }
        items.append(MBFigureItem(label: "Held by", value: p.ownerName))
        return MBFigureGrid(items: items).mbCard()
    }

    @ViewBuilder private func notes(_ p: MarketUI.Position) -> some View {
        switch p.assetClass {
        case .crypto:
            MBStatusPill(text: "Very volatile", state: .tight).frame(maxWidth: .infinity, alignment: .leading)
        case .privateEquity:
            Text("Sells whole, at a discount").mbText(.caption, color: MB.inkSoft).frame(maxWidth: .infinity, alignment: .leading)
        case .fund, .deposit, .partnership, .managed:
            if let n = p.sellNote {
                Text(n).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    @ViewBuilder private func actions(_ p: MarketUI.Position) -> some View {
        HStack(spacing: MB.Space.m) {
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
                    .buttonStyle(MBSecondaryButtonStyle(size: .large))
                    .accessibilityIdentifier("position-buy-more")
            }
        }
    }
}
