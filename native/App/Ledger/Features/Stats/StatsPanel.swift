import SwiftUI
import GameCore
import Simulation

struct StatsPanel: View {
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
            MBCardGrid(items: top(s)) { (item: MBGridItem) in topCell(item, s) }
            records(s)
            weeklyProfit(s)
            companies(s)
            VStack(spacing: MB.Space.gutter) {
                StatsInsightsCards(summary: s.insights, isPro: ent.isPro)
                totals(s)
                links(s)
            }
        }
        .accessibilityIdentifier("stats-overview")
    }

    private func best(_ s: StatsSummary) -> CompanyCardSummary? {
        guard s.companies.count > 1 else { return nil }
        return s.companies.max { (a: CompanyCardSummary, b: CompanyCardSummary) -> Bool in a.weekProfit < b.weekProfit }
    }

    private func top(_ s: StatsSummary) -> [MBGridItem] {
        var items: [MBGridItem] = []
        if best(s) != nil { items.append(MBGridItem(id: "best", span: .half, kind: .half, priority: 0)) }
        if s.worstWeek != nil, s.weeks.count >= 2 { items.append(MBGridItem(id: "worst", span: .half, kind: .half, priority: 1)) }
        items.append(MBGridItem(id: "days", span: .half, kind: .half, priority: 2))
        return items
    }

    @ViewBuilder private func topCell(_ item: MBGridItem, _ s: StatsSummary) -> some View {
        switch item.id {
        case "best": bestCard(s)
        case "worst": worstCard(s)
        default: daysCard(s)
        }
    }

    @ViewBuilder private func bestCard(_ s: StatsSummary) -> some View {
        if let c = best(s) {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("Best company").mbText(.cardTitle, color: MB.ink)
                Text(c.name).mbText(.name, color: MB.inkBright).lineLimit(1)
                Text(profitText(c) + " this week").mbText(.caption, color: MB.inkSoft).lineLimit(1)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .mbCard()
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("stats-best")
        }
    }

    @ViewBuilder private func worstCard(_ s: StatsSummary) -> some View {
        if let w = s.worstWeek, let cur = store.engine?.homeCurrency {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("Worst week").mbText(.cardTitle, color: MB.ink)
                MBMoney(amount: w.profit, currency: cur, role: .cardFigure, kind: .change)
                Text("Week \(w.id)").mbText(.caption, color: MB.inkSoft)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .mbCard()
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("stats-worst")
        }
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

    private func profitText(_ c: CompanyCardSummary) -> String {
        guard let company = store.engine?.state.company(c.id) else { return "" }
        return (c.weekProfit >= 0 ? "+" : "\u{2212}") + store.short(abs(c.weekProfit), in: company)
    }

    @ViewBuilder private func companies(_ s: StatsSummary) -> some View {
        if !s.companies.isEmpty {
            MBRowStack {
                ForEach(s.companies.prefix(14)) { (c: CompanyCardSummary) in
                    StatsCompanyRow(summary: c, profit: profitText(c)) { store.openCompany(c.id, section: .finances) }
                }
            }
            .frame(maxWidth: .infinity)
            .mbCard()
            .accessibilityIdentifier("stats-companies")
        }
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

private struct StatsCompanyRow: View {
    let summary: CompanyCardSummary
    let profit: String
    let onOpen: () -> Void

    var body: some View {
        Button {
            MBHaptics.play(.tick)
            onOpen()
        } label: {
            HStack(spacing: MB.Space.m) {
                MBCrestWell(art: summary.crest, size: .s44, label: summary.name)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(summary.name).mbText(.name, color: MB.ink).lineLimit(1)
                    Text(summary.kindLine).mbText(.caption, color: MB.inkSoft).lineLimit(1)
                }
                Spacer(minLength: MB.Space.xs)
                MBSparkline(points: summary.spark, tone: summary.weekProfit < 0 ? .loss : .gain)
                    .frame(width: 44, height: 24)
                VStack(alignment: .trailing, spacing: MB.Space.xxs) {
                    Text(profit).mbText(.rowFigure, color: summary.weekProfit < -0.5 ? MB.loss : MB.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text("this week").mbText(.micro, color: MB.inkSoft)
                }
            }
            .padding(.horizontal, MB.Space.m)
            .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(summary.name), \(summary.weekProfitSpoken)")
        .accessibilityHint("Opens the company finances")
        .accessibilityIdentifier("stats-company-\(summary.id)")
    }
}
