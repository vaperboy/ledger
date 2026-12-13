import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct CompanyMarketSummary: ScreenSummary {
    var line: MarketUI.CompanyLine?
    var history: [Double]
    var trendPoints: [Double]
    var priceChange: Double
    var rows: [MarketUI.CompareRow]
    var wins: [String]
    var exchangeOpen: Bool

    static func make(_ e: GameEngine, _ id: Int) -> CompanyMarketSummary {
        guard let co = e.state.company(id) else {
            return CompanyMarketSummary(line: nil, history: [], trendPoints: [], priceChange: 0, rows: [], wins: [], exchangeOpen: false)
        }
        let trend: MarketTrend = e.marketTrend(companyID: id)
        return CompanyMarketSummary(line: MarketData.companyLine(e, co), history: MarketData.shareHistory(e, companyID: id), trendPoints: trend.points,
                                    priceChange: trend.priceIndexChangeThisMonth, rows: MarketData.compareRows(e, co), wins: MarketData.whatWins(e, co),
                                    exchangeOpen: LevelGates.isOpen(.exchange, e.state))
    }
}

struct CompanyInMarketPage: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    @State private var next: MarketRoute?
    @State private var reportOpen = false

    var body: some View {
        Group {
            if let e = store.engine, let co = e.state.company(companyID),
               let s = store.summary("market.company.\(companyID)", { CompanyMarketSummary.make($0, companyID) }), let line = s.line {
                MBScroll {
                    hero(s, line)
                    tug(s, line)
                    market(s)
                    wins(s)
                    prices(s)
                    if s.exchangeOpen { exchangeLink }
                    ResearchRow(engine: e, company: co)
                }
                .mbScreen(title: co.name, subtitle: "\(line.trade) \u{00B7} \(line.city)", accent: PhoneApp.market.mbAccent) {
                    if line.level == .marketAnalyst, line.marketKey != nil {
                        MBRoundButton(icon: .document, label: "Analyst report") { reportOpen = true }
                    }
                }
                .mbSheet(isPresented: $reportOpen, title: "Analyst report") {
                    if let key = line.marketKey {
                        Button {
                            let r = store.act { $0.orderMarketReport(marketKey: key) }
                            if case .refused(let why)? = r { store.show(why, tone: "warn") } else { store.show("Report sent to your inbox.", tone: "good") }
                            reportOpen = false
                        } label: {
                            MBRow(title: "Ask your analyst for a report", chevron: true)
                        }
                        .buttonStyle(MBPressStyle())
                    }
                }
                .navigationDestination(item: $next) { (r: MarketRoute) in MarketDestination(route: r) }
            } else {
                MBEmptyState(drawing: .home, title: "This company is no longer open")
                    .mbScreen(title: "Invest", accent: PhoneApp.market.mbAccent)
            }
        }
    }

    private func hero(_ s: CompanyMarketSummary, _ l: MarketUI.CompanyLine) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            if let share = l.share {
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    Text("Your share").mbText(.caption, color: MB.inkSoft)
                    MBRollingFigure(value: share, format: { (v: Double) -> String in NumberStyle.home.percentPoints(v, decimals: 1) }, start: .zero)
                        .mbText(.heroFigure, color: MB.inkBright)
                    HStack(spacing: MB.Space.s) {
                        if let t = l.trend { MBPill(text: MarketFormat.points(t), direction: t > 0.05 ? .up : (t < -0.05 ? .down : .flat)) }
                        if let r = l.rank { Text("#\(r) of \(l.players)").mbText(.caption, color: MB.inkSoft) }
                    }
                }
                .padding(MB.Space.m)
                .frame(maxWidth: .infinity, alignment: .leading)
                .mbCard()
                if s.history.count >= 2 {
                    MBGlowChart(points: s.history, range: .month, labels: [], valueLabels: [])
                }
            } else {
                VStack(alignment: .leading, spacing: MB.Space.xs) {
                    Text("Your share").mbText(.caption, color: MB.inkSoft)
                    Text("It shows once this company has sold something.").mbText(.body, color: MB.ink)
                }
                .padding(MB.Space.m)
                .frame(maxWidth: .infinity, alignment: .leading)
                .mbCard()
            }
        }
        .accessibilityIdentifier("market-company-hero")
    }

    @ViewBuilder private func tug(_ s: CompanyMarketSummary, _ l: MarketUI.CompanyLine) -> some View {
        if let mine = l.share, let rival = s.rows.first(where: { (r: MarketUI.CompareRow) -> Bool in !r.mine }),
           let theirs = Double(rival.shareText.replacingOccurrences(of: "%", with: "")) {
            ShareTugBar(mine: mine, rival: theirs / 100, rivalName: rival.name)
        }
    }

    @ViewBuilder private func market(_ s: CompanyMarketSummary) -> some View {
        if !s.rows.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("Your market").mbText(.cardTitle, color: MB.ink)
                VStack(spacing: 0) {
                    ForEach(Array(s.rows.enumerated()), id: \.element.id) { (pair: (offset: Int, element: MarketUI.CompareRow)) in
                        if pair.offset > 0 {
                            Rectangle().fill(MB.hair).frame(height: 1).padding(.leading, MBRowMetrics.separatorInset)
                        }
                        compareRow(pair.element)
                    }
                }
                .padding(.horizontal, MB.Space.m)
                .mbCard()
            }
        }
    }

    private func compareRow(_ r: MarketUI.CompareRow) -> some View {
        let subtitle: String = [r.sizeWord, r.moneyWord].filter { !$0.isEmpty }.joined(separator: " \u{00B7} ")
        return MBRow(title: r.mine ? "You" : r.name, subtitle: subtitle, isNew: r.mine, trailing: {
            VStack(alignment: .trailing, spacing: MB.Space.xs) {
                Text(r.shareText).mbText(.rowFigure, color: MB.ink)
                if !r.priceText.isEmpty { Text(r.priceText).mbText(.caption, color: MB.inkSoft) }
                if r.forSale { MBStatusPill(text: "For sale", state: .mark) }
            }
        })
    }

    @ViewBuilder private func wins(_ s: CompanyMarketSummary) -> some View {
        if !s.wins.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("What wins here").mbText(.cardTitle, color: MB.ink)
                ForEach(s.wins, id: \.self) { (w: String) in
                    HStack(alignment: .top, spacing: MB.Space.s) {
                        Circle().fill(MB.brass).frame(width: 6, height: 6).padding(.top, MB.Space.s)
                        Text(w).mbText(.body, color: MB.ink)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder private func prices(_ s: CompanyMarketSummary) -> some View {
        if s.trendPoints.count >= 2 {
            let steady: Bool = abs(s.priceChange) < 0.0005
            let text: String = steady ? "Prices are steady this month" : "Prices \(s.priceChange > 0 ? "up" : "down") \(NumberStyle.home.percentPoints(abs(s.priceChange) * 100, decimals: 1)) this month"
            HStack(spacing: MB.Space.m) {
                Text(text).mbText(.cardTitle, color: MB.ink).lineLimit(2)
                Spacer(minLength: MB.Space.s)
                MBSparkline(points: s.trendPoints, tone: steady ? .neutral : (s.priceChange > 0 ? .gain : .loss))
                    .frame(width: 96, height: 30)
            }
        }
    }

    private var exchangeLink: some View {
        Button { next = .prices } label: {
            MBRow(title: "Raw materials and energy", chevron: true)
                .padding(.horizontal, MB.Space.m)
                .mbCard()
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier("market-company-exchange")
    }
}

struct ShareTugBar: View {
    var mine: Double
    var rival: Double
    var rivalName: String
    @Environment(\.mbMotion) private var motion

    var body: some View {
        let a: Double = min(max(mine, 0), 1)
        let b: Double = min(max(rival, 0), 1 - a)
        VStack(spacing: MB.Space.xs) {
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(MB.well)
                    Capsule().fill(MB.litBrass).frame(width: g.size.width * a)
                    Capsule().fill(MB.inkFaint).frame(width: g.size.width * b)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
            .frame(height: 10)
            .animation(motion.reduceMotion ? MBMotion.resolved(.fade) : MBMotion.resolved(.gauge), value: a)
            .animation(motion.reduceMotion ? MBMotion.resolved(.fade) : MBMotion.resolved(.gauge), value: b)
            HStack {
                Text("You").mbText(.micro, color: MB.inkSoft)
                Spacer(minLength: MB.Space.s)
                Text(rivalName).mbText(.micro, color: MB.inkSoft)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
