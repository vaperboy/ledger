import SwiftUI
import Countries
import GameCore
import Simulation
import Businesses

struct HomeResultsSummary: ScreenSummary {
    var headline: String
    var week: String
    var profit: HomeProfitSummary
    var netWorth: Double
    var change: Double?
    var changeDays: Int

    static func make(_ e: GameEngine) -> HomeResultsSummary {
        let since: HistoryChange? = e.netWorthChange(days: ChangeWords.days)
        let named: [(name: String, profit: Double)] = e.state.liveCompanies.map { (co: Company) -> (name: String, profit: Double) in
            (name: co.name, profit: e.businessResults(companyID: co.id)?.lastSevenDays.estimatedProfit ?? 0)
        }
        return HomeResultsSummary(headline: HomeDayWords.resultsHeadline(e.recentDayList),
                                  week: HomeDayWords.weekHeadline(total: e.playerLastSevenDays.estimatedProfit, companies: named), profit: HomeSummary.makeProfit(e),
                                  netWorth: e.netWorth.total, change: since?.amount, changeDays: since?.days ?? 0)
    }

    static func unit(_ range: HomeProfitRange, daily: Bool) -> String {
        range == .week && daily ? "day" : range.rawValue
    }

    static func bestTitle(unit: String, points: [Double]) -> String {
        guard let last = points.last, let best = points.max(), last >= best else { return "Best " + unit }
        return "Your best " + unit + " yet"
    }

    static func startWords(_ range: HomeProfitRange, points: Int) -> String {
        "Chart starts " + range.span(points)
    }

    static func worthTitle(change: Double, days: Int) -> String {
        let ago: String = days == 1 ? "1 day ago" : "\(days) days ago"
        return (change < 0 ? "Less than " : "More than ") + ago
    }
}

struct HomeResultsPage: View {
    @Environment(GameStore.self) private var store
    @Environment(\.mbSheetLook) private var sheetLook
    @Environment(\.dynamicTypeSize) private var type
    @DayKept("home.range") private var range: HomeProfitRange = .week

    var body: some View {
        let summary: HomeResultsSummary? = store.summary("home.results") { HomeResultsSummary.make($0) }
        LookPage(title: "Results", detail: "All your companies") {
            if let summary { content(summary) }
        }
    }

    @ViewBuilder private func content(_ s: HomeResultsSummary) -> some View {
        let look: PlayerLook = PlayerLook.forBackground(id: PlayerLook.equippedBackgroundID())
        let series: HomeProfitSeries = s.profit.of(range)
        let daily: Bool = range == .week && s.profit.recent.count >= 2
        let points: [Double] = daily ? s.profit.recent.map(\.profit) : series.points
        VStack(alignment: .leading, spacing: MB.Space.m) {
            Text(range == .week ? s.week : s.headline).mbText(.momentTitle, color: look.ink).fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("results-headline")
            MBPillToggle(selection: $range, items: HomeProfitRange.allCases, title: { $0.title },
                         identifier: { "profit-range-" + $0.rawValue }, label: "Profit period")
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text(range.heading).mbText(.caption, color: look.soft).accessibilityIdentifier("home-profit-title")
                Text(s.profit.currency.change(series.total))
                    .mbText(.displayFigure, color: look.money(series.total))
                    .contentTransition(.numericText(value: series.total))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                if points.count < 2 {
                    Text(range.emptyText).mbText(.caption, color: look.soft)
                } else if daily {
                    MBDayBars(bars: s.profit.recent.map { MBDayBars.Bar(label: $0.weekday, value: $0.profit) }, currency: s.profit.currency,
                              caption: "Each day", gain: look.gain, loss: look.loss, soft: look.soft, ink: look.ink, line: look.line)
                } else {
                    MBGlowLine(points: points, label: "Profit by " + range.rawValue, spoken: series.spoken, height: 112)
                        .id(range)
                    Text(HomeResultsSummary.startWords(range, points: points.count)).mbText(.caption, color: look.soft)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("home-profit")
            VStack(spacing: 0) {
                if points.count >= 2, let best = points.max() {
                    let day: String? = daily ? s.profit.recent.first { $0.profit == best }?.weekday : nil
                    row(HomeResultsSummary.bestTitle(unit: HomeResultsSummary.unit(range, daily: daily), points: points),
                        (day.map { $0 + ", " } ?? "") + s.profit.currency.change(best), color: look.ink, look: look)
                    hairline(look)
                }
                row("Net worth", s.profit.currency.amount(s.netWorth), color: look.ink, look: look)
                if let change = s.change, s.changeDays > 0 {
                    hairline(look)
                    row(HomeResultsSummary.worthTitle(change: change, days: s.changeDays), s.profit.currency.change(change), color: look.money(change), look: look)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, MB.Space.s)
    }

    private func hairline(_ look: PlayerLook) -> some View { Rectangle().fill(look.line).frame(height: 1) }

    private func row(_ title: String, _ value: String, color: Color, look: PlayerLook) -> some View {
        let layout: AnyLayout = type.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: MB.Space.xxs))
            : AnyLayout(HStackLayout(spacing: MB.Space.s))
        return layout {
            Text(title).mbText(.body, color: look.soft).fixedSize(horizontal: false, vertical: true)
            if !type.isAccessibilitySize { Spacer(minLength: MB.Space.s) }
            Text(value).mbText(.rowFigure, color: color).lineLimit(1).minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, minHeight: MB.Space.row, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
