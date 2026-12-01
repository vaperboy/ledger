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
            MBCardGrid(items: top(s)) { (item: MBGridItem) in topCell(item, s) }
            MBCardGrid(items: s.companies.prefix(14).map { (c: CompanyCardSummary) -> MBGridItem in
                MBGridItem(id: "company.\(c.id)", span: .half, kind: .half, priority: c.id)
            }) { (item: MBGridItem) in
                if let c = s.companies.first(where: { (c: CompanyCardSummary) -> Bool in "company.\(c.id)" == item.id }) {
                    CompanyCard(summary: c)
                }
            }
            VStack(spacing: MB.Space.gutter) {
                StatsInsightsCards(summary: s.insights, isPro: ent.isPro)
                totals(s)
                records(s)
                links(s)
            }
        }
        .accessibilityIdentifier("stats-overview")
    }

    private func top(_ s: StatsSummary) -> [MBGridItem] {
        var items: [MBGridItem] = [
            MBGridItem(id: "networth", span: .full, kind: .hero, priority: 0),
            MBGridItem(id: "networth.chart", span: .full, kind: .fit, priority: 1),
            MBGridItem(id: "level", span: .half, kind: .half, priority: 2),
            MBGridItem(id: "days", span: .half, kind: .half, priority: 3),
        ]
        if s.week != nil { items.append(MBGridItem(id: "week", span: .full, kind: .fit, priority: 4)) }
        return items
    }

    @ViewBuilder private func topCell(_ item: MBGridItem, _ s: StatsSummary) -> some View {
        switch item.id {
        case "networth": NetWorthBankCard(summary: s.netWorth)
        case "networth.chart": NetWorthChartCard(summary: s.netWorth)
        case "level": levelCard(s)
        case "days": daysCard(s)
        default: weekCard(s)
        }
    }

    private func levelCard(_ s: StatsSummary) -> some View {
        HStack(spacing: MB.Space.m) {
            MBRingGauge(value: s.levelProgress, label: "Level progress", tone: .brass, size: .s64, centreText: "\(s.level)")
            VStack(alignment: .leading, spacing: 2) {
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

    @ViewBuilder private func weekCard(_ s: StatsSummary) -> some View {
        if let w = s.week, let cur = store.engine?.homeCurrency {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("Last week").mbText(.cardTitle, color: MB.ink)
                HStack(alignment: .top, spacing: MB.Space.m) {
                    figure("Sales", MBMoney(amount: w.sales, currency: cur, role: .rowFigure))
                    figure("Costs", MBMoney(amount: w.costs, currency: cur, role: .rowFigure, kind: .cost))
                    figure("Profit", MBMoney(amount: w.profit, currency: cur, role: .rowFigure, kind: .change))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
            .accessibilityIdentifier("stats-week")
        }
    }

    private func figure<F: View>(_ label: String, _ value: F) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).mbText(.caption, color: MB.inkSoft)
            value
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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
            MBEmptyState(drawing: .glyph(.trophy), title: "Your best weeks and biggest wins appear here as you play.")
                .frame(maxWidth: .infinity)
                .mbCard()
                .accessibilityIdentifier("stats-records")
        } else {
            MBRowStack {
                if s.records.bestWeek > 0 {
                    MBRow(title: "Best single week", trailing: { Text(store.short(s.records.bestWeek)).mbText(.rowFigure, color: MB.inkBright) })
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

struct NetWorthBankCard: View {
    @Environment(GameStore.self) private var store
    let summary: NetWorthSummary
    @ObservedObject private var season = SeasonModel.shared

    var body: some View {
        MBBankCard(summary: summary.card, style: .net, skin: MBSkinCatalog.skin(season.pass.equipped[SeasonReward.Kind.bankCard.rawValue]), onTap: { store.openApp(.stats) })
            .accessibilityIdentifier("stats-networth")
    }
}

struct NetWorthChartCard: View {
    let summary: NetWorthSummary
    @State private var range: NetWorthCardRange = .month

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Net worth over time").mbText(.cardTitle, color: MB.ink)
            MBSegmented(selection: $range, items: NetWorthCardRange.allCases, title: { (r: NetWorthCardRange) in r.rawValue }, style: .range, label: "Range")
            MBGlowChart(points: summary.series[range] ?? [], range: range, labels: summary.labels[range] ?? [],
                        valueLabels: summary.valueLabels[range] ?? [], accessibilityValue: summary.spoken[range] ?? "")
                .frame(height: MBGlowChart.height)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .accessibilityIdentifier("stats-networth-chart")
    }
}

struct CompanyCard: View {
    @Environment(GameStore.self) private var store
    let summary: CompanyCardSummary

    var body: some View {
        Button {
            MBHaptics.play(.tick)
            store.openCompany(summary.id, section: .finances)
        } label: {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                HStack(spacing: MB.Space.s) {
                    if let art = summary.crest ?? summary.picture {
                        MBArt(art, contentMode: .fill)
                            .frame(width: 36, height: 36)
                            .clipShape(RoundedRectangle(cornerRadius: MB.Radius.thumb, style: .continuous))
                    }
                    Spacer(minLength: 0)
                    MBStatusPill(text: summary.statusText, state: summary.status)
                }
                Text(summary.name).mbText(.name, color: MB.ink).lineLimit(1)
                Text(profit).mbText(.rowFigure, color: summary.weekProfit < 0 ? MB.loss : MB.inkBright).lineLimit(1)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .mbCard()
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("stats-company-\(summary.id)")
    }

    private var profit: String {
        guard let co = store.engine?.state.companies.first(where: { (c: Company) -> Bool in c.id == summary.id }) else { return "" }
        return store.short(summary.weekProfit, in: co)
    }
}
