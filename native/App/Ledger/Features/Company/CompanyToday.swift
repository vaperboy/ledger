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
    var openSales: () -> Void
    var openResults: () -> Void
    var openStock: () -> Void
    var run: (CompanyDashboardSummary.Target) -> Void
    var openMore: () -> Void

    var body: some View {
        let id: Int = company.id
        let page: CompanyDashboardSummary = store.refreshedSummary("coDashboard\(id)", live: tabActive) { (e: GameEngine) -> CompanyDashboardSummary in
            CompanyDashboardSummary.make(e, companyID: id)
        } ?? CompanyDashboardSummary.make(engine, companyID: id)
        let s: CompanyTodaySummary = CompanyTodaySummary.make(engine, companyID: id, page: page)
        let cur: Currency = engine.currency(for: company)
        VStack(alignment: .leading, spacing: MB.Space.gutter) {
            if s.status == .sold || s.status == .bust {
                CompanyHeadline(text: s.verdict)
            } else {
                headline(s, cur)
                mainCard(s.main)
                if let week = s.week, s.traded { weekCard(week, page, cur) }
                if company.managerID != nil && s.status == .open { ManagerHomeRow(companyID: id) }
                rows(s)
            }
        }
        .onChange(of: page.issues.first?.id) { (old: String?, new: String?) in
            if old != nil && new == nil && s.status == .open { MBHaptics.play(.outcomeGood) }
        }
    }

    private func money(_ v: Double, _ cur: Currency) -> String {
        MBMoneyFormat.parts(abs(v), currency: cur, signed: false, short: false).text
    }

    private func headline(_ s: CompanyTodaySummary, _ cur: Currency) -> some View {
        let closed: Bool = s.status == .closed
        let left: Double = s.week?.left ?? 0
        return CompanyHeadline(text: closed ? "Closed for now." : CompanyTodayWords.headline(left: left, traded: s.traded),
                               money: money(left, cur), good: left >= 0, line: closed ? s.verdict : s.line)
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

    private func weekCard(_ week: CompanyWeekMoney, _ page: CompanyDashboardSummary, _ cur: Currency) -> some View {
        let peak: Double = max(week.cameIn, week.wentOut, 1)
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(alignment: .firstTextBaseline) {
                Text("Last 7 days").mbText(.name, color: MB.ink)
                Spacer(minLength: MB.Space.s)
                Button { MBHaptics.play(.select); openResults() } label: {
                    HStack(spacing: MB.Space.xs) {
                        Text("Day by day").mbText(.caption, color: MB.inkSoft)
                        MBIconView(.chevron, size: MB.Icon.s, color: MB.inkFaint)
                    }
                    .frame(minHeight: MB.Space.touch)
                    .contentShape(Rectangle())
                }
                .buttonStyle(MBPressStyle())
                .accessibilityIdentifier("company-day-by-day")
            }
            moneyBar("Came in", week.cameIn, peak, MB.gain, cur)
            moneyBar("Went out", week.wentOut, peak, MB.loss, cur)
            if let now = page.today {
                Text("Today so far " + (now < 0 ? "\u{2212}" : "+") + money(now, cur)).mbText(.caption, color: MB.inkSoft)
                    .accessibilityIdentifier("company-made-today")
            }
            if let live = page.live, live.hasData {
                Text(live.label + ": " + live.centre + " " + live.caption).mbText(.caption, color: MB.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("company-live")
            }
        }
        .mbCard()
        .accessibilityIdentifier("company-week")
    }

    private func moneyBar(_ label: String, _ value: Double, _ peak: Double, _ color: Color, _ cur: Currency) -> some View {
        HStack(spacing: MB.Space.s) {
            Text(label).mbText(.caption, color: MB.inkSoft).frame(width: 72, alignment: .leading)
            GeometryReader { (proxy: GeometryProxy) in
                Capsule().fill(color)
                    .frame(width: max(6, proxy.size.width * CGFloat(max(0, value) / peak)), height: MB.Space.s)
                    .frame(maxHeight: .infinity, alignment: .center)
            }
            .frame(height: MB.Space.l)
            Text(money(value, cur)).mbText(.rowFigure, color: MB.ink).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func rows(_ s: CompanyTodaySummary) -> some View {
        VStack(spacing: 0) {
            if let offers = s.offers {
                CompanyRowLink(title: offers.title, detail: offers.detail, id: "company-row-prices", leading: {
                    ProductPicture(keys: offers.artKeys, name: offers.best.isEmpty ? offers.title : offers.best)
                }, action: openSales)
                MBHairline()
            } else if FarmFactory.handles(company.type) {
                CompanyRowLink(title: "What you grow", detail: "", id: "company-row-prices", leading: {
                    CompanySlot { MBIconView(.tag, size: MB.Icon.s, color: MB.ink) }
                }, action: openSales)
                MBHairline()
            }
            if s.suppliesShown {
                CompanyRowLink(title: "Supplies", detail: supplyWords(s.shortage), warning: s.shortage != nil, id: "company-row-supplies", leading: {
                    CompanySlot { MBIconView(.cart, size: MB.Icon.s, color: MB.ink) }
                }, action: openStock)
                MBHairline()
            }
            if s.others > 0 {
                CompanyRowLink(title: s.others == 1 ? "1 more thing needs you" : "\(s.others) more things need you", detail: "", id: "company-more-needs", leading: {
                    CompanySlot { MBIconView(.inbox, size: MB.Icon.s, color: MB.caution) }
                }, action: openMore)
            }
        }
    }

    private func supplyWords(_ shortage: SupplyShortage?) -> String {
        guard let shortage else { return "Enough for now" }
        return CompanyTodayWords.list(shortage.names) + (shortage.names.count == 1 ? " runs out " : " run out ") + (shortage.days < 1 ? "today" : "tomorrow")
    }
}

struct CompanyDayByDay: View {
    @Environment(\.mbTabActive) var tabActive
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var company: Company

    var body: some View {
        let id: Int = company.id
        let s: CompanyDashboardSummary = store.refreshedSummary("coDashboard\(id)", live: tabActive) { (e: GameEngine) -> CompanyDashboardSummary in
            CompanyDashboardSummary.make(e, companyID: id)
        } ?? CompanyDashboardSummary.make(engine, companyID: id)
        let cur: Currency = engine.currency(for: company)
        if let chart = s.chart { bars(chart, cur) }
        if let hours = s.hours { CompanyHoursCard(hours: hours) }
        if let live = s.live, s.trading {
            MBRow(title: live.label, subtitle: live.caption, leading: { EmptyView() }, trailing: {
                Text(live.centre).mbText(.rowFigure, color: live.hasData && live.fraction >= 0.95 ? MB.caution : MB.ink)
            })
            .mbCard()
            .accessibilityIdentifier("company-kpis")
        }
    }

    private func bars(_ chart: CompanyDashboardSummary.Chart, _ cur: Currency) -> some View {
        let words: (title: String, total: String) = CompanyDashboardSummary.chartWords(chart, currency: cur)
        return CompanyBars(title: words.title, total: words.total, values: chart.values, labels: chart.labels, spoken: words.title + ", " + words.total)
            .accessibilityIdentifier("company-week-profit")
    }
}

struct CompanyManageHeadline: View {
    @Environment(\.mbTabActive) var tabActive
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var company: Company
    var run: (CompanyDashboardSummary.Target) -> Void
    var order: () -> Void

    var body: some View {
        let id: Int = company.id
        let page: CompanyDashboardSummary = store.refreshedSummary("coDashboard\(id)", live: tabActive) { (e: GameEngine) -> CompanyDashboardSummary in
            CompanyDashboardSummary.make(e, companyID: id)
        } ?? CompanyDashboardSummary.make(engine, companyID: id)
        let s: CompanyTodaySummary = CompanyTodaySummary.make(engine, companyID: id, page: page)
        if let shortage = s.shortage {
            CompanyHeadline(text: (shortage.names.count == 1 ? "1 supply runs out " : "\(shortage.names.count) supplies run out ") + (shortage.days < 1 ? "today." : "tomorrow."))
            CompanyAlertCard(text: CompanyTodayWords.list(shortage.names)) {
                Button("Order") { MBHaptics.play(.tick); order() }
                    .buttonStyle(CompanyAlertButtonStyle())
                    .accessibilityIdentifier("company-order")
            }
        } else if let issue = page.issues.first {
            CompanyHeadline(text: issue.title + ".")
            CompanyAlertCard(text: issue.sub) {
                Button(issue.action) { MBHaptics.play(.tick); run(issue.target) }
                    .buttonStyle(CompanyAlertButtonStyle())
                    .accessibilityIdentifier("company-needs-" + issue.id)
            }
        } else {
            CompanyHeadline(text: page.verdict.isEmpty ? "Everything is running." : page.verdict)
        }
    }
}
