import SwiftUI
import Countries
import GameCore
import Simulation

struct StatsPanel: View {
    @Environment(GameStore.self) var store
    @Environment(Entitlements.self) private var ent

    var body: some View {
        Group {
            if let s = store.summary("stats", { (e: GameEngine) -> StatsSummary in StatsSummary.make(e) }) {
                content(s)
            } else {
                Color.clear
            }
        }
        .accessibilityIdentifier("stats-app")
    }

    private func content(_ s: StatsSummary) -> some View {
        MBScroll {
            topTiles(s)
            records(s)
            weeklyProfit(s)
            companies(s)
            VStack(spacing: MB.Space.gutter) {
                StatsInsightsCards(summary: s.insights, isPro: ent.isPro)
                totals(s)
                statementsLink
            }
        }
        .accessibilityIdentifier("stats-overview")
    }

    private func best(_ s: StatsSummary) -> CompanyCardSummary? {
        guard s.companies.count > 1 else { return nil }
        return s.companies.max { (a: CompanyCardSummary, b: CompanyCardSummary) -> Bool in a.weekProfit < b.weekProfit }
    }

    private func topTiles(_ s: StatsSummary) -> some View {
        VStack(spacing: MB.Space.gutter) {
            if let c = best(s) {
                ProfileTile(tone: .amber, value: c.name, label: "Best company, " + profitText(c) + " in the last 7 days")
                    .accessibilityElement(children: .combine)
            }
            HStack(spacing: MB.Space.gutter) {
                worstTile(s)
                ProfileTile(tone: .plum, value: "\(s.days)", label: "Days in business")
                    .accessibilityElement(children: .combine)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("stats-top")
    }

    @ViewBuilder private func worstTile(_ s: StatsSummary) -> some View {
        if let w = s.worstWeek, s.weeks.count >= 2, let cur = store.engine?.homeCurrency {
            ProfileTile(tone: .pink, value: cur.change(w.profit, compact: true), label: "Worst week, week \(w.id)")
                .accessibilityElement(children: .combine)
        }
    }

    private func profitText(_ c: CompanyCardSummary) -> String {
        guard let company = store.engine?.state.company(c.id) else { return "" }
        return (c.weekProfit >= 0 ? "+" : "\u{2212}") + store.compact(abs(c.weekProfit), in: company)
    }

    @ViewBuilder private func companies(_ s: StatsSummary) -> some View {
        if !s.companies.isEmpty {
            MBRowStack {
                ForEach(s.companies.prefix(14)) { (c: CompanyCardSummary) in
                    StatsCompanyRow(summary: c, profit: profitText(c)) { store.openCompany(c.id, section: .results) }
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
                           spoken: "Weekly profit, last \(Figures.counted(s.weeks.count, "week", "weeks")), latest " + cur.amount(s.weeks.last?.profit ?? 0))
                if let last = s.weeks.last {
                    HStack {
                        Text("Last 7 days, after tax").mbText(.caption, color: MB.inkSoft)
                        Spacer(minLength: MB.Space.s)
                        MBMoney(amount: last.profit, currency: cur, role: .rowFigure, kind: .change, countsUp: true)
                    }
                    HStack {
                        Text("Before tax").mbText(.caption, color: MB.inkSoft)
                        Spacer(minLength: MB.Space.s)
                        MBMoney(amount: s.beforeTax, currency: cur, role: .rowFigure, kind: .change)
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
                    MBRow(title: t.label, trailing: { MBMoney(amount: t.amount, currency: cur, countsUp: true) })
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
                    MBRow(title: "Best day", trailing: { Text(store.compact(s.records.bestDay)).mbText(.rowFigure, color: MB.inkBright) })
                }
                if s.records.bestWeek > 0 {
                    MBRow(title: "Best week", trailing: { Text(store.compact(s.records.bestWeek)).mbText(.rowFigure, color: MB.inkBright) })
                }
                if s.records.biggestSale > 0 {
                    MBRow(title: "Biggest sale", trailing: { Text(store.compact(s.records.biggestSale)).mbText(.rowFigure, color: MB.inkBright) })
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

    private var statementsLink: some View {
        Button {
            MBHaptics.play(.tick)
            store.openBank(tab: .statements)
        } label: {
            MBRow(title: "Bank statements", subtitle: "Every payment in and out, by company, week, month and year", chevron: true)
        }
        .buttonStyle(MBRowButtonStyle())
        .frame(maxWidth: .infinity)
        .mbCard()
        .accessibilityIdentifier("stats-statements")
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
            CompanyRow(identity: summary.identity, detail: summary.kindLine) {
                MBSparkline(points: summary.spark, tone: summary.weekProfit < 0 ? .loss : .gain)
                    .frame(width: 44, height: 24)
                VStack(alignment: .trailing, spacing: MB.Space.xxs) {
                    Text(profit).mbText(.rowFigure, color: summary.weekProfit < -0.5 ? MB.loss : MB.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text("last 7 days").mbText(.micro, color: MB.inkSoft)
                }
            }
            .padding(.horizontal, MB.Space.m)
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(summary.name), \(summary.weekProfitSpoken)")
        .accessibilityHint("Opens the company finances")
        .accessibilityIdentifier("stats-company-\(summary.id)")
    }
}
