import SwiftUI
import GameCore
import Countries
import Finance
import Businesses
import Events
import Simulation

enum CompanyMoneyPart: String, CaseIterable, Hashable {
    case summary = "Summary", settings = "Settings"
    static let tabs: [CompanyMoneyPart] = [.summary, .settings]
    var title: String { self == .settings ? "Company settings" : rawValue }
}

enum CompanyStatsPeriod: String, CaseIterable, Hashable {
    case month = "This month", year = "This year"
    var kind: ReportPeriodKind { self == .month ? .month : .year }
}

struct FinancesSummary: ScreenSummary {
    struct Warning: Equatable, Sendable {
        enum Tone: Sendable { case loss, caution, info }
        var text: String
        var tone: Tone
    }

    var stats: CompanyOverviewStats?
    var monthRevenue: Double
    var monthProfit: Double
    var lastWeekRevenue: Double
    var lastMonthProfit: Double?
    var margin: Double?
    var warnings: [Warning]
    var loansTotal: Double
    var loansMonthly: Double
    var loanCount: Int
    var payables: Double
    var dueWithin30Days: Double
    var recordCount: Int
    var closed: Bool
    var ownsAll: Bool

    var changeVsLastMonth: Double? { lastMonthProfit.map { monthProfit - $0 } }

    static func make(_ engine: GameEngine, company: Company, period: CompanyStatsPeriod, currency: Currency) -> FinancesSummary {
        let o = engine.financeOverview(companyID: company.id)
        let stats = engine.companyOverviewStats(companyID: company.id, period: period.kind)
        let allLoans = engine.state.loans.filter { $0.companyID == company.id }
        let live = allLoans.filter { $0.balance > 0 }
        let missed = allLoans.reduce(0) { $0 + $1.int("miss") }
        let called = company.int("loanCall")
        let weeksLeft = called - engine.state.week
        let sup = company.int("supCut")
        let billsOwed = (company.payables["rent"] ?? 0) + (company.payables["other"] ?? 0)
        var warnings: [Warning] = []
        if called != 0 {
            warnings.append(Warning(text: "The bank has called the loan: pay the next instalment within \(max(0, weeksLeft).weeksText) or the company is wound up.", tone: .loss))
        } else if missed > 0 {
            warnings.append(Warning(text: "\(missed) loan instalment\(missed == 1 ? "" : "s") missed. Unpaid interest and a penalty were added to the loan.", tone: .loss))
        }
        if company.flag("loanFrozen") { warnings.append(Warning(text: "Credit restricted: no new loans until the instalments are back on track.", tone: .caution)) }
        if sup >= 2 {
            warnings.append(Warning(text: "Suppliers have stopped delivering stock until the overdue bills are paid.", tone: .loss))
        } else if sup == 1 {
            warnings.append(Warning(text: "Suppliers only deliver stock against cash in the account.", tone: .caution))
        }
        if !warnings.isEmpty && billsOwed > 0 {
            warnings.append(Warning(text: "Rent and supplier bills waiting for month end: \(currency.short(billsOwed)).", tone: .info))
        }
        return FinancesSummary(
            stats: stats,
            monthRevenue: o.monthRevenue,
            monthProfit: o.monthProfit,
            lastWeekRevenue: company.lastWeekRevenue,
            lastMonthProfit: company.monthlyHistory.last?.profit,
            margin: o.monthRevenue > 0 ? o.monthProfit / o.monthRevenue : nil,
            warnings: warnings,
            loansTotal: live.reduce(0) { $0 + $1.balance },
            loansMonthly: live.reduce(0) { $0 + $1.monthlyPayment },
            loanCount: live.count,
            payables: company.payables.values.reduce(0, +),
            dueWithin30Days: o.dueWithin30Days,
            recordCount: engine.supplierRecords(companyID: company.id)?.count ?? 0,
            closed: company.status == .closed,
            ownsAll: company.ownership >= 99.5 && SaleListings.canSell(engine.state, companyID: company.id)
        )
    }
}

struct CompanyMoney: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var company: Company
    @Binding var part: CompanyMoneyPart

    var body: some View {
        CompanyMoneySummary(engine: engine, company: company, part: $part)
            .onChange(of: part) { (_: CompanyMoneyPart, new: CompanyMoneyPart) in
                guard new != .summary else { return }
                part = .summary
                store.push(.companySettings(company.id))
            }
    }
}

struct MoneyPageDestination: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(GameStore.self) var store
    var part: CompanyMoneyPart
    var companyID: Int

    var body: some View {
        if let e = store.engine, let co = e.state.company(companyID) {
            MBScroll { content(e, co) }
                .mbScreen(title: part.title, subtitle: co.name)
        } else {
            MBEmptyState(drawing: .emptyCompanyGone, title: "This company no longer exists.", actionTitle: "Back", action: { dismiss() })
                .frame(maxWidth: .infinity, minHeight: 360)
                .padding(.top, MB.Space.xxl)
                .accessibilityIdentifier("empty-companyGone")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .mbScreen(title: part.title)
        }
    }

    @ViewBuilder private func content(_ e: GameEngine, _ co: Company) -> some View {
        switch part {
        case .summary: EmptyView()
        case .settings: CompanySettings(engine: e, company: co)
        }
    }
}

struct CompanyMoneySummary: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var company: Company
    @Binding var part: CompanyMoneyPart
    @State private var period: CompanyStatsPeriod = .year

    var body: some View {
        let cur = engine.currency(for: company)
        if let s = store.summary("finances.\(company.id).\(period.rawValue)", { (e: GameEngine) -> FinancesSummary in
            FinancesSummary.make(e, company: company, period: period, currency: cur)
        }) {
            MBCardGrid(items: items(s)) { (item: MBGridItem) in cell(item, s, cur) }
        }
    }

    private func items(_ s: FinancesSummary) -> [MBGridItem] {
        var out: [MBGridItem] = [MBGridItem(id: "headline", span: .full, kind: .fit, priority: 0)]
        if !s.warnings.isEmpty { out.append(MBGridItem(id: "stress", span: .full, kind: .fit, priority: 1)) }
        out.append(MBGridItem(id: "costs", span: .full, kind: .fit, priority: 2))
        out.append(MBGridItem(id: "owed", span: .half, kind: .half, priority: 3))
        if s.recordCount > 0 { out.append(MBGridItem(id: "records", span: .half, kind: .half, priority: 4)) }
        out.append(MBGridItem(id: "settings", span: .full, kind: .strip, priority: 5))
        if s.stats != nil { out.append(MBGridItem(id: "legal", span: .full, kind: .fit, priority: 6)) }
        out.append(MBGridItem(id: "labour", span: .full, kind: .fit, priority: 7))
        return out
    }

    @ViewBuilder private func cell(_ item: MBGridItem, _ s: FinancesSummary, _ cur: Currency) -> some View {
        switch item.id {
        case "headline": headline(s, cur)
        case "stress": stress(s)
        case "costs": CompanyCostsCard(summary: s, currency: cur, period: $period)
        case "owed": owed(s, cur)
        case "records": records(s)
        case "settings": settings(s)
        case "legal": CompanyLegalCard(summary: s, currency: cur, company: company)
        default: CompanyLabourCard(engine: engine, company: company)
        }
    }

    private func headline(_ s: FinancesSummary, _ cur: Currency) -> some View {
        let marginText: String = s.margin.map { NumberStyle.home.percent($0, decimals: 0) } ?? "\u{2013}"
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            MBHeroFigure(label: "Profit this month", amount: s.monthProfit, currency: cur, delta: s.changeVsLastMonth, deltaCaption: "on last month")
            HStack(alignment: .top, spacing: MB.Space.m) {
                figure("Revenue this month", MBMoney(amount: s.monthRevenue, currency: cur, role: .rowFigure))
                figure("Sales last week", MBMoney(amount: s.lastWeekRevenue, currency: cur, role: .rowFigure))
                figure("Margin", Text(marginText).mbText(.rowFigure, color: (s.margin ?? 0) < 0 ? MB.loss : MB.inkBright))
            }
            if s.warnings.isEmpty {
                HStack(spacing: MB.Space.s) {
                    Circle().fill(MB.gain).frame(width: 7, height: 7)
                    Text("Paying on time").mbText(.caption, color: MB.inkSoft)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .accessibilityIdentifier("finances-headline")
    }

    private func figure<V: View>(_ label: String, _ value: V) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(label).mbText(.caption, color: MB.inkSoft)
            value
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func stress(_ s: FinancesSummary) -> some View {
        let worst: Color = s.warnings.contains { $0.tone == .loss } ? MB.loss : MB.caution
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            Capsule().fill(worst).frame(height: 2)
            MBRowStack {
                ForEach(Array(s.warnings.enumerated()), id: \.offset) { (_: Int, w: FinancesSummary.Warning) in
                    MBRow(title: w.text, leading: { MBIconView(w.tone == .info ? .info : .warning, size: MB.Icon.s, color: tint(w.tone)) }, trailing: { EmptyView() })
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .accessibilityIdentifier("finances-stress")
    }

    private func tint(_ t: FinancesSummary.Warning.Tone) -> Color {
        switch t {
        case .loss: return MB.loss
        case .caution: return MB.caution
        case .info: return MB.inkSoft
        }
    }

    private func owed(_ s: FinancesSummary, _ cur: Currency) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Owed").mbText(.cardTitle, color: MB.ink)
            MBMoney(amount: s.loansTotal, currency: cur, role: .cardFigure, kind: .cost)
            Text("Loans" + (s.loanCount > 0 ? ", \(cur.short(s.loansMonthly)) a month" : "")).mbText(.caption, color: MB.inkSoft).lineLimit(2)
            Text("Bills " + cur.short(s.payables)).mbText(.caption, color: s.dueWithin30Days > 0 ? MB.caution : MB.inkSoft)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .mbCard()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("finances-owed")
    }

    private func records(_ s: FinancesSummary) -> some View {
        NavigationLink {
            ScrollView { CompanySupplierRecords(companyID: company.id).padding(.horizontal, MB.Space.page).padding(.top, MB.Space.m) }
                .scrollIndicators(.hidden)
                .mbScreen(title: "Supplier records", subtitle: company.name)
        } label: {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("Records").mbText(.cardTitle, color: MB.ink)
                Text("\(s.recordCount)").mbText(.cardFigure, color: MB.inkBright)
                Text(s.recordCount == 1 ? "supplier" : "suppliers").mbText(.caption, color: MB.inkSoft)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .mbCard()
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("finances-records")
    }

    private func settings(_ s: FinancesSummary) -> some View {
        Button { part = .settings } label: {
            HStack(spacing: MB.Space.m) {
                Text("Company settings").mbText(.name, color: MB.ink)
                Spacer(minLength: MB.Space.s)
                if s.closed { Text("Closed for now").mbText(.caption, color: MB.caution) }
                MBIconView(.chevron, size: 14, color: MB.inkFaint)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .mbCard()
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("finances-settings")
    }
}
