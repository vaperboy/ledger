import SwiftUI
import GameCore
import Countries
import Finance
import Businesses
import Events
import Simulation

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
        let billsOwed = engine.state.bills.owed("rent", by: company.id) + engine.state.bills.owed("other", by: company.id)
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
            warnings.append(Warning(text: "Suppliers only deliver stock against cash in your account.", tone: .caution))
        }
        if !warnings.isEmpty && billsOwed > 0 {
            warnings.append(Warning(text: "Rent and supplier bills waiting for month end: \(currency.short(billsOwed)).", tone: .info))
        }
        return FinancesSummary(
            stats: stats,
            monthRevenue: o.monthRevenue,
            monthProfit: o.monthProfit,
            lastWeekRevenue: company.lastWeekRevenue,
            lastMonthProfit: company.activityHistory.last?.profit,
            margin: o.monthRevenue > 0 ? o.monthProfit / o.monthRevenue : nil,
            warnings: warnings,
            loansTotal: live.reduce(0) { $0 + $1.balance },
            loansMonthly: live.reduce(0) { $0 + $1.monthlyPayment },
            loanCount: live.count,
            payables: engine.state.bills.totalOwed(by: company.id),
            dueWithin30Days: o.dueWithin30Days,
            recordCount: engine.supplierRecords(companyID: company.id)?.count ?? 0,
            ownsAll: company.ownership >= 99.5 && SaleListings.canSell(engine.state, companyID: company.id)
        )
    }
}

struct CompanySettingsScreen: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(GameStore.self) var store
    var companyID: Int

    var body: some View {
        if let e = store.engine, let co = e.state.company(companyID) {
            MBScroll { CompanySettings(engine: e, company: co) }
                .mbScreen(title: "Company settings", subtitle: co.name)
        } else {
            MBEmptyState(drawing: .emptyCompanyGone, title: "This company no longer exists.", actionTitle: "Back", action: { dismiss() })
                .frame(maxWidth: .infinity, minHeight: 360)
                .padding(.top, MB.Space.xxl)
                .accessibilityIdentifier("empty-companyGone")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .mbScreen(title: "Company settings")
        }
    }
}

struct CompanyMoneySummary: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var company: Company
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
        if s.recordCount > 0 { out.append(MBGridItem(id: "records", span: .full, kind: .fit, priority: 4)) }
        if s.stats != nil { out.append(MBGridItem(id: "legal", span: .full, kind: .fit, priority: 6)) }
        out.append(MBGridItem(id: "labour", span: .full, kind: .fit, priority: 7))
        out.append(MBGridItem(id: "statements", span: .full, kind: .fit, priority: 8))
        return out
    }

    @ViewBuilder private func cell(_ item: MBGridItem, _ s: FinancesSummary, _ cur: Currency) -> some View {
        switch item.id {
        case "headline": headline(s, cur)
        case "stress": stress(s)
        case "costs": CompanyCostsCard(summary: s, currency: cur, period: $period)
        case "records": records(s)
        case "legal": CompanyLegalCard(summary: s, currency: cur, company: company)
        case "statements": statements
        default: CompanyLabourCard(engine: engine, company: company)
        }
    }

    private func headline(_ s: FinancesSummary, _ cur: Currency) -> some View {
        let today: Double = DayAccrual.profitToday(live)
        let yesterday: Double = DayAccrual.profitYesterday(live)
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            MBHeadline(label: "Profit today", change: .against(today - yesterday, { (v: Double) -> String in cur.short(v) }, since: "yesterday")) {
                MBMoney(amount: today, currency: cur, role: .displayFigure, kind: .change)
            }
            MBFigureList(rows: rows(s, cur), more: more(s, cur), identifier: "finances-figures")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityIdentifier("finances-headline")
    }

    private func rows(_ s: FinancesSummary, _ cur: Currency) -> [MBFigureItem] {
        let change: String = s.changeVsLastMonth.map { (d: Double) -> String in cur.short(d, signed: true) + " on last month" } ?? ""
        return [MBFigureItem(label: "Profit this month", value: cur.short(s.monthProfit, signed: true), note: change, tint: MB.change(s.monthProfit)),
                MBFigureItem(label: "Revenue this month", value: cur.short(s.monthRevenue)),
                MBFigureItem(label: "Cash", value: cur.short(engine.state.cash), tint: engine.state.cash < 0 ? MB.loss : MB.ink)]
    }

    private func more(_ s: FinancesSummary, _ cur: Currency) -> [MBFigureItem] {
        let marginText: String = s.margin.map { NumberStyle.home.percent($0, decimals: 0) } ?? "\u{2013}"
        var out: [MBFigureItem] = [MBFigureItem(label: "Sales last week", value: cur.short(s.lastWeekRevenue)),
                                   MBFigureItem(label: "Margin", value: marginText, tint: (s.margin ?? 0) < 0 ? MB.loss : MB.ink),
                                   MBFigureItem(label: "Loans owed", value: cur.short(s.loansTotal),
                                                note: s.loanCount > 0 ? cur.short(s.loansMonthly) + " a month" : "")]
        out.append(MBFigureItem(label: "Bills to pay", value: cur.short(s.payables), tint: s.dueWithin30Days > 0 ? MB.caution : MB.ink))
        return out
    }

    private var live: Company { engine.state.company(company.id) ?? company }

    private var statements: some View {
        Button {
            MBHaptics.play(.tick)
            store.openBank(tab: .statements)
        } label: {
            MBRow(title: "Bank statements", subtitle: "Your account, with every payment for \(company.name)", chevron: true)
        }
        .buttonStyle(MBRowButtonStyle())
        .frame(maxWidth: .infinity)
        .mbCard()
        .accessibilityIdentifier("finances-statements")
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

    private func records(_ s: FinancesSummary) -> some View {
        NavigationLink {
            ScrollView { CompanySupplierRecords(companyID: company.id).padding(.horizontal, MB.Space.page).padding(.top, MB.Space.m) }
                .scrollIndicators(.hidden)
                .mbScreen(title: "Supplier records", subtitle: company.name)
        } label: {
            MBRow(title: "Supplier records", subtitle: s.recordCount == 1 ? "1 supplier" : "\(s.recordCount) suppliers", chevron: true)
        }
        .buttonStyle(MBRowButtonStyle())
        .frame(maxWidth: .infinity)
        .mbCard()
        .accessibilityIdentifier("finances-records")
    }
}
