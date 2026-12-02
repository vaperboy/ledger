import SwiftUI
import GameCore
import Simulation

struct StatsApp: View {
    @Environment(GameStore.self) var store
    @Environment(Entitlements.self) private var ent
    @State private var pushed: ReportKind?

    var body: some View {
        Group {
            if let s = store.summary("stats", { (e: GameEngine) -> StatsSummary in StatsSummary.make(e) }) {
                content(s)
            } else {
                Color.clear
            }
        }
        .mbScreen(title: "Stats", subtitle: PhoneApp.stats.subtitle, accent: PhoneApp.stats.mbAccent)
        .navigationDestination(item: $pushed) { (k: ReportKind) in
            ReportsContent(kind: k).mbScreen(title: "Reports", subtitle: "Week, month and year")
        }
        .task { open(store.appRequest) }
        .onChange(of: store.appRequest) { _, r in open(r) }
        .accessibilityIdentifier("stats-app")
    }

    private func open(_ r: AppRequest?) {
        if case .reports(let k)? = r { pushed = k }
    }

    private func content(_ s: StatsSummary) -> some View {
        MBScroll {
            records(s)
            weeklyProfit(s)
            MBCardGrid(items: top(s)) { (item: MBGridItem) in topCell(item, s) }
            MBCardGrid(items: s.companies.prefix(14).map { (c: CompanyCardSummary) -> MBGridItem in
                MBGridItem(id: "company.\(c.id)", span: .half, kind: .half, priority: c.id)
            }) { (item: MBGridItem) in
                if let c = s.companies.first(where: { (c: CompanyCardSummary) -> Bool in "company.\(c.id)" == item.id }) {
                    CompanyCard(summary: c, wide: false, first: false, onOpen: { store.openCompany(c.id, section: .finances) })
                }
            }
            VStack(spacing: MB.Space.gutter) {
                StatsInsightsCards(summary: s.insights, isPro: ent.isPro)
                totals(s)
                links(s)
            }
        }
        .accessibilityIdentifier("stats-overview")
    }

    private func top(_ s: StatsSummary) -> [MBGridItem] {
        [
            MBGridItem(id: "level", span: .half, kind: .half, priority: 0),
            MBGridItem(id: "days", span: .half, kind: .half, priority: 1),
        ]
    }

    @ViewBuilder private func topCell(_ item: MBGridItem, _ s: StatsSummary) -> some View {
        if item.id == "level" { levelCard(s) } else { daysCard(s) }
    }

    private func levelCard(_ s: StatsSummary) -> some View {
        HStack(spacing: MB.Space.m) {
            MBRingGauge(value: s.levelProgress, label: "Level progress", tone: .brass, size: .s64, centre: "\(s.level)")
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text("Level").mbText(.cardTitle, color: MB.ink)
                Text(s.rank).mbText(.caption, color: MB.inkSoft).lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .mbCard()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("stats-level")
    }

    private func daysCard(_ s: StatsSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Days in business").mbText(.cardTitle, color: MB.ink)
            MBRollingFigure(value: Double(s.days), format: { (v: Double) -> String in String(Int(v)) })
                .mbText(.cardFigure, color: MB.inkBright)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .mbCard()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("stats-days")
    }

    @ViewBuilder private func weeklyProfit(_ s: StatsSummary) -> some View {
        if s.weeks.count >= 2, let cur = store.engine?.homeCurrency {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                Text("Profit and loss by week").mbText(.cardTitle, color: MB.ink)
                MBBarSlots(values: s.weeks.map { (w: StatsSummary.Week) -> Double? in w.profit },
                           labels: s.weeks.map { (w: StatsSummary.Week) -> String in "\(w.id)" },
                           currentIndex: s.weeks.count - 1,
                           spoken: "Weekly profit, last \(s.weeks.count) weeks, latest " + cur.display(s.weeks.last?.profit ?? 0))
                if let last = s.weeks.last {
                    HStack {
                        Text("Last week").mbText(.caption, color: MB.inkSoft)
                        Spacer(minLength: MB.Space.s)
                        MBMoney(amount: last.profit, currency: cur, role: .rowFigure, kind: .change)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
            .accessibilityIdentifier("stats-week")
        }
    }

    @ViewBuilder private func totals(_ s: StatsSummary) -> some View {
        if !s.totals.isEmpty, let cur = store.engine?.homeCurrency {
            MBRowStack {
                ForEach(s.totals) { (t: StatsSummary.Total) in
                    MBRow(title: t.label, trailing: { MBMoney(amount: t.amount, currency: cur) })
                }
            }
            .frame(maxWidth: .infinity)
            .mbCard()
            .accessibilityIdentifier("stats-totals")
        }
    }

    @ViewBuilder private func records(_ s: StatsSummary) -> some View {
        if s.records.isEmpty {
            MBEmptyState(drawing: .trophy, title: "Your best weeks and biggest wins appear here as you play.")
                .frame(maxWidth: .infinity)
                .mbCard()
                .accessibilityIdentifier("stats-records")
        } else {
            MBRowStack {
                if s.records.bestDay > 0 {
                    MBRow(title: "Best day", trailing: { Text(store.short(s.records.bestDay)).mbText(.rowFigure, color: MB.inkBright) })
                }
                if s.records.bestWeek > 0 {
                    MBRow(title: "Best week", trailing: { Text(store.short(s.records.bestWeek)).mbText(.rowFigure, color: MB.inkBright) })
                }
                if s.records.biggestSale > 0 {
                    MBRow(title: "Biggest sale", trailing: { Text(store.short(s.records.biggestSale)).mbText(.rowFigure, color: MB.inkBright) })
                }
                if s.records.bestStreak > 1 {
                    MBRow(title: "Longest run of growing weeks", trailing: { Text("\(s.records.bestStreak)").mbText(.rowFigure, color: MB.inkBright) })
                }
                if s.records.companiesSold > 0 {
                    MBRow(title: "Companies sold", trailing: { Text("\(s.records.companiesSold)").mbText(.rowFigure, color: MB.inkBright) })
                }
            }
            .frame(maxWidth: .infinity)
            .mbCard()
            .accessibilityIdentifier("stats-records")
        }
    }

    private func links(_ s: StatsSummary) -> some View {
        MBRowStack {
            NavigationLink {
                ReportsContent().mbScreen(title: "Reports", subtitle: "Week, month and year")
            } label: {
                MBRow(title: "Reports", subtitle: "Week, month and year", chevron: true)
            }
            .buttonStyle(MBRowButtonStyle())
            .accessibilityIdentifier("stats-reports")
            NavigationLink {
                ActivityView()
            } label: {
                MBRow(title: "Where the money went", chevron: true)
            }
            .buttonStyle(MBRowButtonStyle())
            .accessibilityIdentifier("stats-money")
            NavigationLink {
                AnnualReportsScreen()
            } label: {
                MBRow(title: "Annual reports", chevron: true)
            }
            .buttonStyle(MBRowButtonStyle())
            .accessibilityIdentifier("stats-annual")
        }
        .frame(maxWidth: .infinity)
        .mbCard()
    }
}
