import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct CompanyTodaySummary: ScreenSummary {
    enum Main: Equatable, Sendable {
        case offer(CompanyDashboardSummary.Offer)
        case issue(CompanyDashboardSummary.Issue)
        case supplies(SupplyShortage)
        case grow(StoreGrowth)
        case none
    }

    struct Offers: Equatable, Sendable {
        var title: String
        var detail: String
        var best: String
        var artKeys: [String]
        var onSale: Int
        var total: Int
    }

    var status: CompanyStatus
    var verdict: String
    var week: CompanyWeekMoney?
    var traded: Bool
    var line: String
    var main: Main
    var others: Int
    var offers: Offers?
    var suppliesShown: Bool
    var shortage: SupplyShortage?

    static func main(offer: CompanyDashboardSummary.Offer?, issues: [CompanyDashboardSummary.Issue], shortage: SupplyShortage?, growth: StoreGrowth?) -> Main {
        if let offer { return .offer(offer) }
        if let loss = issues.first(where: { (i: CompanyDashboardSummary.Issue) -> Bool in i.tone == .loss }) { return .issue(loss) }
        if let shortage { return .supplies(shortage) }
        if let first = issues.first { return .issue(first) }
        if let growth { return .grow(growth) }
        return .none
    }

    static func rest(_ issues: [CompanyDashboardSummary.Issue], after main: Main) -> [CompanyDashboardSummary.Issue] {
        guard case .issue(let shown) = main else { return issues }
        return issues.filter { (i: CompanyDashboardSummary.Issue) -> Bool in i.id != shown.id }
    }

    static func make(_ e: GameEngine, companyID: Int, page: CompanyDashboardSummary) -> CompanyTodaySummary {
        guard let co = e.state.company(companyID) else {
            return CompanyTodaySummary(status: .bust, verdict: "", week: nil, traded: false, line: "", main: .none, others: 0, offers: nil, suppliesShown: false, shortage: nil)
        }
        let sections: [CompanySection] = CompanyDetailView.availableSections(co, e)
        let suppliesOpen: Bool = sections.contains(.operations) && e.levelOpen(.suppliers) && !e.supplierGoods(companyID: companyID).isEmpty
        let shortage: SupplyShortage? = suppliesOpen && co.status == .open ? e.supplyShortage(companyID: companyID) : nil
        let week: CompanyWeekMoney? = e.companyWeek(companyID: companyID)
        let need: String? = (week?.left ?? 0) < 0 ? e.salesNeed(companyID: companyID).flatMap { (n: SalesNeed) -> String? in
            CompanyTodayWords.needLine(n, words: e.offerWords(companyID: companyID))
        } : nil
        let pick: Main = main(offer: page.offer, issues: page.issues, shortage: shortage, growth: page.growth)
        var others: Int = page.issues.count
        if case .issue = pick { others -= 1 }
        return CompanyTodaySummary(status: co.status, verdict: page.verdict, week: week, traded: !page.dayProfits.isEmpty,
                                   line: need ?? page.reason, main: pick, others: max(0, others),
                                   offers: sections.contains(.operations) && !FarmFactory.handles(co.type) ? offers(e, co) : nil,
                                   suppliesShown: suppliesOpen, shortage: shortage)
    }

    static func offers(_ e: GameEngine, _ co: Company) -> Offers {
        let items: [SalesItem] = e.salesItems(companyID: co.id)
        let choices: [SalesItemChoice] = e.salesItemChoices(companyID: co.id)
        let total: Int = choices.isEmpty ? items.count : choices.count
        let best: SalesItem? = items.max { (a: SalesItem, b: SalesItem) -> Bool in a.recentRevenue < b.recentRevenue }
        let name: String = best?.name ?? choices.first?.name ?? ""
        let detail: String
        if items.isEmpty {
            detail = "Nothing on sale yet"
        } else {
            let sold: String = (best?.recentRevenue ?? 0) > 0 ? ". Best: \(name)" : ""
            detail = "\(items.count) of \(max(total, items.count)) on sale" + sold
        }
        return Offers(title: e.offerWords(companyID: co.id).title, detail: detail, best: name, artKeys: ProductArt.keys(co, name: name),
                      onSale: items.count, total: max(total, items.count))
    }
}

struct CompanyHeadline: View {
    var text: String
    var money: String = ""
    var good: Bool = true
    var line: String = ""
    @Environment(\.mbPalette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(words).mbText(.pageTitle, color: MB.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("company-headline")
            if !line.isEmpty { Text(line).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var words: AttributedString {
        let parts: [String] = text.components(separatedBy: "{money}")
        var out = AttributedString(parts[0])
        guard parts.count > 1 else { return out }
        var amount = AttributedString(money)
        amount.foregroundColor = good ? palette.look.gain : palette.look.loss
        out.append(amount)
        out.append(AttributedString(parts[1]))
        return out
    }
}

struct CompanyRowLink<Leading: View>: View {
    var title: String
    var detail: String
    var warning: Bool = false
    var id: String
    @ViewBuilder var leading: () -> Leading
    var action: () -> Void

    var body: some View {
        Button { MBHaptics.play(.select); action() } label: {
            HStack(spacing: MB.Space.m) {
                leading()
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(title).mbText(.name, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                    if !detail.isEmpty { Text(detail).mbText(.caption, color: warning ? MB.caution : MB.inkSoft).fixedSize(horizontal: false, vertical: true) }
                }
                Spacer(minLength: MB.Space.s)
                MBIconView(.chevron, size: MB.Icon.s, color: MB.inkFaint)
            }
            .padding(.vertical, MB.Space.s)
            .frame(maxWidth: .infinity, minHeight: MB.Space.touch, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(id)
    }
}

struct CompanyToday: View {
    @Environment(\.mbTabActive) var tabActive
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var company: Company
    var openStock: () -> Void
    var run: (CompanyDashboardSummary.Target) -> Void
    var openManage: () -> Void
    @State private var manager = false

    var body: some View {
        let id: Int = company.id
        let page: CompanyDashboardSummary = store.refreshedSummary("coDashboard\(id)", live: tabActive) { (e: GameEngine) -> CompanyDashboardSummary in
            CompanyDashboardSummary.make(e, companyID: id)
        } ?? CompanyDashboardSummary.make(engine, companyID: id)
        let s: CompanyTodaySummary = CompanyTodaySummary.make(engine, companyID: id, page: page)
        let cur: Currency = engine.currency(for: company)
        VStack(alignment: .leading, spacing: MB.Space.gutter) {
            if s.status == .sold || s.status == .bust || s.status == .closed {
                CompanyStoppedToday(engine: engine, company: company, others: s.others, openManage: openManage)
            } else if let mid = company.managerID, s.traded {
                managed(page, s, cur, mid)
            } else {
                figures(page, s, id, cur)
                mainCard(s.main)
                chart(page, cur)
                if !s.traded, let live = page.live, !live.hasData { firstDay(live) }
            }
        }
        .navigationDestination(isPresented: $manager) { ManagerPage(companyID: company.id).environment(store) }
        .onChange(of: page.issues.first?.id) { (old: String?, new: String?) in
            if old != nil && new == nil && s.status == .open { MBHaptics.play(.outcomeGood) }
        }
    }

    @ViewBuilder private func chart(_ page: CompanyDashboardSummary, _ cur: Currency) -> some View {
        if let hours = page.hours {
            CompanyHoursCard(hours: hours)
        } else if let chart = page.chart {
            CompanyDayBars(chart: chart, currency: cur)
        }
    }

    private func firstDay(_ live: CompanyDashboardSummary.Live) -> some View {
        MBRow(title: live.label, subtitle: live.caption, leading: { EmptyView() }, trailing: {
            Text(live.centre).mbText(.rowFigure, color: MB.ink)
        })
        .mbCard()
        .accessibilityIdentifier("company-kpis")
    }

    private func figures(_ page: CompanyDashboardSummary, _ s: CompanyTodaySummary, _ id: Int, _ cur: Currency) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .bottom, spacing: MB.Space.m) {
                    month(s, id, cur).fixedSize()
                    Spacer(minLength: MB.Space.s)
                    rating(page, .trailing)
                }
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    month(s, id, cur)
                    rating(page, .leading)
                }
            }
            if !s.line.isEmpty { Text(s.line).mbText(.body, color: MB.ink).fixedSize(horizontal: false, vertical: true) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func month(_ s: CompanyTodaySummary, _ id: Int, _ cur: Currency) -> some View {
        CompanyMonthFigure(label: "This month", value: s.traded ? engine.companyMonth(companyID: id)?.profit : nil, currency: cur)
            .accessibilityIdentifier("company-month")
    }

    @ViewBuilder private func rating(_ page: CompanyDashboardSummary, _ alignment: HorizontalAlignment) -> some View {
        if let rating = page.rating {
            Button { MBHaptics.play(.select); store.openReviews(companyID: company.id) } label: {
                VStack(alignment: alignment, spacing: MB.Space.xxs) {
                    Text(NumberStyle.home.number(rating, decimals: 1) + " of 5").mbText(.body, color: MB.ink)
                    Text(page.reviews.countText("review")).mbText(.caption, color: MB.inkSoft)
                }
                .fixedSize()
                .frame(minHeight: MB.Space.touch)
                .contentShape(Rectangle())
            }
            .buttonStyle(MBPressStyle())
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("company-row-customers")
        }
    }

    @ViewBuilder private func managed(_ page: CompanyDashboardSummary, _ s: CompanyTodaySummary, _ cur: Currency, _ managerID: Int) -> some View {
        let headline: String = s.line.isEmpty ? "Your manager runs it today." : s.line
        Text(headline).mbText(.pageTitle, color: MB.ink)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("company-headline")
        CompanyFacts(facts: managedFacts(page, cur, s))
        if let week = s.week, week.oneOff != 0 {
            Text(CompanyTodayWords.oneOffLine(cur.amount(abs(week.oneOff)), cost: week.oneOff < 0)).mbText(.caption, color: MB.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("company-one-off")
        }
        mainCard(s.main)
        if page.week.count >= 2 {
            CompanyDayBars(chart: CompanyDashboardSummary.Chart(kind: .profit, values: page.week, labels: CompanyDashboardSummary.dayLabels(page.week.count, engine.state)), currency: cur, showsFigures: true, total: s.week?.left)
        }
        managerRow(managerID)
    }

    private func managedFacts(_ page: CompanyDashboardSummary, _ cur: Currency, _ s: CompanyTodaySummary) -> [CompanyFact] {
        var out: [CompanyFact] = []
        if let today = page.today {
            out.append(CompanyFact(value: cur.amount(today), label: "today", tone: today < -0.5 ? MB.loss : MB.gain))
        }
        let week: Double = s.week?.left ?? page.week.reduce(0, +)
        out.append(CompanyFact(value: cur.amount(week), label: "in 7 days", tone: week < -0.5 ? MB.loss : MB.gain))
        if let live = page.live, live.hasData { out.append(CompanyFact(value: live.centre, label: live.label.lowercased())) }
        return out
    }

    private func managerRow(_ managerID: Int) -> some View {
        let name: String = engine.state.people[managerID]?.name ?? "Your manager"
        let first: String = name.split(separator: " ").first.map(String.init) ?? name
        return HStack(spacing: MB.Space.m) {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text("\(first) runs the \(engine.tradeName(company).lowercased())").mbText(.name, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                Text("Your manager").mbText(.caption, color: MB.inkSoft)
            }
            Spacer(minLength: MB.Space.s)
            Button("Talk") { MBHaptics.play(.tick); manager = true }
                .buttonStyle(MBSecondaryButtonStyle(size: .small))
                .accessibilityIdentifier("manager-row")
        }
        .frame(minHeight: MB.Space.touch)
    }

    @ViewBuilder private func mainCard(_ main: CompanyTodaySummary.Main) -> some View {
        switch main {
        case .offer(let offer):
            CompanyAlertCard(text: offer.title, detail: offer.detail) {
                HStack(spacing: MB.Space.s) {
                    Button(offer.accept) { MBHaptics.play(.tick); store.settleDayOffer(take: true) }
                        .buttonStyle(CompanyAlertButtonStyle())
                        .accessibilityIdentifier("company-offer-take")
                    Button("No thanks") { MBHaptics.play(.tick); store.settleDayOffer(take: false) }
                        .buttonStyle(CompanyAlertButtonStyle(filled: false))
                        .accessibilityIdentifier("company-offer-pass")
                }
            }
        case .issue(let issue):
            alert(issue.title, issue.sub, issue.action, "company-needs-" + issue.id) { run(issue.target) }
        case .supplies(let shortage):
            alert(CompanyTodayWords.running(shortage), "", "Order", "company-order") { openStock() }
        case .grow(let growth):
            alert("Ready to grow", "\(growth.turnedAwayPerDay) people a day are turned away. You can pay for a second place.", "Second place",
                  "company-ready-to-grow") { run(.ops(.premises)) }
        case .none:
            EmptyView()
        }
    }

    private func alert(_ title: String, _ detail: String, _ action: String, _ id: String, _ go: @escaping () -> Void) -> some View {
        CompanyAlertCard(text: title, detail: detail) {
            Button(action) { MBHaptics.play(.tick); go() }
                .buttonStyle(CompanyAlertButtonStyle())
                .accessibilityIdentifier(id)
        }
    }
}

struct CompanyMonthFigure: View {
    var label: String
    var value: Double?
    var currency: Currency
    var line: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(label).mbText(.body, color: MB.inkSoft)
            if let value {
                MBRollingFigure(value: value, currency: currency, role: .bigFigure, kind: .change, tint: value < -0.5 ? MB.loss : MB.gain, feedback: false)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
            } else {
                Text("No full day yet").mbText(.pageTitle, color: MB.ink)
            }
            if !line.isEmpty { Text(line).mbText(.body, color: MB.ink).fixedSize(horizontal: false, vertical: true) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

struct CompanyDayBars: View {
    var chart: CompanyDashboardSummary.Chart
    var currency: Currency
    var showsFigures = false
    var total: Double? = nil

    var body: some View {
        let words: (title: String, total: String) = CompanyDashboardSummary.chartWords(chart, currency: currency, total: total)
        CompanyBars(title: words.title, total: words.total, values: chart.values, labels: chart.labels, spoken: words.title + ", " + words.total,
                    figures: showsFigures ? chart.values.map { (v: Double) -> String in currency.compact(v) } : [])
            .accessibilityIdentifier("company-week-profit")
    }
}

struct CompanyMonthResults: View {
    var engine: GameEngine
    var company: Company

    var body: some View {
        if let month = engine.companyMonth(companyID: company.id) {
            let cur: Currency = engine.currency(for: company)
            VStack(alignment: .leading, spacing: MB.Space.m) {
                CompanyMonthFigure(label: "Profit, last 30 days, estimated", value: month.profit, currency: cur)
                if month.days.count > 1 {
                    MBSparkline(points: month.days, tone: month.profit < 0 ? .loss : .gain, height: 72, tinted: true)
                }
            }
            .accessibilityIdentifier("company-month-results")
        }
    }
}
