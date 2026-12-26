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
    @Environment(\.mbAmbient) private var ambient
    @Environment(\.mbAccent) private var accent
    @Environment(\.dynamicTypeSize) private var type
    var engine: GameEngine
    var company: Company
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
            if s.status == .sold || s.status == .bust || s.status == .closed {
                CompanyStoppedToday(engine: engine, company: company, others: s.others, openMore: openMore)
            } else {
                figures(page, s, id, cur)
                mainCard(s.main)
                if let hours = page.hours {
                    CompanyHoursCard(hours: hours)
                } else if let chart = page.chart {
                    CompanyDayBars(chart: chart, currency: cur)
                }
                strip(page)
                facts(page)
                needs(page, s.main)
                if !page.sellers.isEmpty { products(page, cur) }
            }
        }
        .onChange(of: page.issues.first?.id) { (old: String?, new: String?) in
            if old != nil && new == nil && s.status == .open { MBHaptics.play(.outcomeGood) }
        }
    }

    private func figures(_ page: CompanyDashboardSummary, _ s: CompanyTodaySummary, _ id: Int, _ cur: Currency) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: MB.Space.m) {
                    month(s, id, cur).fixedSize()
                    Spacer(minLength: MB.Space.s)
                    madeToday(page, cur, .trailing)
                }
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    month(s, id, cur)
                    madeToday(page, cur, .leading)
                }
            }
            if !s.line.isEmpty { Text(s.line).mbText(.body, color: MB.ink).fixedSize(horizontal: false, vertical: true) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func month(_ s: CompanyTodaySummary, _ id: Int, _ cur: Currency) -> some View {
        CompanyMonthFigure(label: "Last 30 days", value: s.traded ? engine.companyMonth(companyID: id)?.profit : nil, currency: cur)
            .accessibilityIdentifier("company-month")
    }

    @ViewBuilder private func madeToday(_ page: CompanyDashboardSummary, _ cur: Currency, _ alignment: HorizontalAlignment) -> some View {
        if let today = page.today {
            VStack(alignment: alignment, spacing: MB.Space.xxs) {
                Text("Today, estimated").mbText(.caption, color: MB.inkSoft)
                MBRollingFigure(value: today, currency: cur, role: .cardFigure, kind: .change, tint: today < -0.5 ? MB.loss : (today > 0.5 ? MB.gain : MB.inkSoft), feedback: false)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                if let before = page.yesterday {
                    Text(MBMoneyFormat.parts(today - before, currency: cur, signed: true, short: false).text + " vs yesterday").mbText(.caption, color: MB.inkSoft)
                }
            }
            .fixedSize()
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("company-made-today")
        }
    }

    private struct Tile: Identifiable {
        var id: String
        var label: String
        var value: String
        var sub: String
        var tint: Color
    }

    private func tiles(_ page: CompanyDashboardSummary) -> [Tile] {
        var out: [Tile] = []
        if let d = page.stockDays {
            let text: String = d < 1 ? "Under a day" : (d >= 99 ? "99+ days" : d < 1.05 ? "1 day" : NumberStyle.home.number(d, decimals: d < 10 ? 1 : 0) + " days")
            out.append(Tile(id: "stock", label: "Stock left", value: text, sub: "at this week's pace", tint: d < 2 ? MB.caution : MB.ink))
        }
        if page.staffTotal > 0, page.staffByHour.count == 24 {
            let on: Int = page.staffByHour[min(23, max(0, ambient.phase.clockHour))]
            out.append(Tile(id: "staff", label: "On shift", value: "\(on) of \(page.staffTotal)", sub: on == 0 ? "no one at this hour" : "working now", tint: MB.ink))
        }
        return out
    }

    @ViewBuilder private func strip(_ page: CompanyDashboardSummary) -> some View {
        let all: [Tile] = tiles(page)
        if !all.isEmpty {
            let one = GridItem(.flexible(), spacing: MB.Space.m, alignment: .topLeading)
            LazyVGrid(columns: Array(repeating: one, count: type.isAccessibilitySize ? 1 : all.count), alignment: .leading, spacing: MB.Space.m) {
                ForEach(all) { (t: Tile) in
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text(t.label).mbText(.caption, color: MB.inkSoft)
                        Text(t.value).mbText(.cardFigure, color: t.tint).lineLimit(1).minimumScaleFactor(0.6)
                        Text(t.sub).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(MB.Space.l)
            .background(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).fill(MBInk(MB.well)))
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("company-kpis")
        }
    }

    @ViewBuilder private func facts(_ page: CompanyDashboardSummary) -> some View {
        if page.places != nil || page.rating != nil {
            VStack(spacing: 0) {
                if let p = page.places {
                    factRow("team", .team, "Team", CompanyPlaceWords.filled(p), p.open.isEmpty ? MB.inkSoft : MB.caution) { run(.tab(.team)) }
                }
                if let rating = page.rating {
                    if page.places != nil { MBHairline() }
                    factRow("customers", .person, "Customers",
                            rating.formatted(.number.precision(.fractionLength(1))) + " of 5, " + page.reviews.countText("review"), MB.inkSoft) { run(.page(.customers)) }
                }
            }
        }
    }

    private func factRow(_ id: String, _ icon: MBIcon, _ title: String, _ value: String, _ color: Color, _ go: @escaping () -> Void) -> some View {
        Button { MBHaptics.play(.select); go() } label: {
            HStack(spacing: MB.Space.m) {
                MBIconView(icon, size: MB.Icon.m, color: MB.ink)
                Text(title).mbText(.name)
                Spacer(minLength: MB.Space.s)
                Text(value).mbText(.body, color: color).multilineTextAlignment(.trailing)
                MBIconView(.chevron, size: MB.Icon.s, color: MB.inkFaint)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, MB.Space.m)
            .frame(maxWidth: .infinity, minHeight: MB.Space.touch, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("company-row-" + id)
    }

    @ViewBuilder private func needs(_ page: CompanyDashboardSummary, _ main: CompanyTodaySummary.Main) -> some View {
        let rest: [CompanyDashboardSummary.Issue] = CompanyTodaySummary.rest(page.issues, after: main)
        if !rest.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("Also needs you").mbText(.overline, color: MB.inkSoft)
                VStack(spacing: 0) {
                    ForEach(Array(rest.enumerated()), id: \.element.id) { (n: Int, i: CompanyDashboardSummary.Issue) in
                        if n > 0 { MBHairline().padding(.leading, MBRowMetrics.separatorInset) }
                        issueRow(i)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func issueRow(_ i: CompanyDashboardSummary.Issue) -> some View {
        Button { MBHaptics.play(.tick); run(i.target) } label: {
            MBRow(title: i.title, subtitle: i.sub, leading: {
                slot { MBIconView(i.icon, size: MB.Icon.s, color: i.tone == .loss ? MB.loss : MB.caution) }
            }, trailing: {
                Text(i.action).mbText(.caption, color: accent.color)
            })
            .contentShape(Rectangle())
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier("company-needs-" + i.id)
    }

    private func products(_ page: CompanyDashboardSummary, _ cur: Currency) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(alignment: .firstTextBaseline) {
                Text(page.sellsServices ? "Top services" : "Top sellers").mbText(.overline, color: MB.inkSoft)
                Spacer(minLength: MB.Space.s)
                Button { MBHaptics.play(.select); run(.page(.sales)) } label: {
                    Text("All").mbText(.caption, color: accent.color)
                }
                .buttonStyle(MBPressStyle())
                .accessibilityIdentifier("company-products-all")
            }
            VStack(spacing: 0) {
                ForEach(Array(page.sellers.enumerated()), id: \.element.id) { (n: Int, p: CompanyDashboardSummary.Seller) in
                    if n > 0 { MBHairline().padding(.leading, MBRowMetrics.separatorInset) }
                    sellerRow(n, p, cur)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func sellerRow(_ n: Int, _ p: CompanyDashboardSummary.Seller, _ cur: Currency) -> some View {
        let sold: String = p.recentUnits > 0 ? ItemPriceWords.units(p.recentUnits) + " sold" : "none sold yet"
        return Button { MBHaptics.play(.select); run(.page(.sales)) } label: {
            MBRow(title: p.name, subtitle: [sold, p.status].joined(separator: " \u{00B7} "), leading: {
                slot { Text("\(n + 1)").mbText(.rowFigure, color: n == 0 ? accent.color : MB.inkSoft) }
            }, trailing: {
                VStack(alignment: .trailing, spacing: 0) {
                    MBMoney(amount: p.recentRevenue, currency: cur, role: .rowFigure)
                    Text("last 7 days").mbText(.micro, color: MB.inkFaint)
                }
            })
            .contentShape(Rectangle())
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier("company-product-\(p.id)")
    }

    private func slot<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .frame(width: 36, height: 36)
            .background(RoundedRectangle(cornerRadius: MB.Radius.slot, style: .continuous).fill(MBInk(MB.well)))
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
        if let chart = s.chart { CompanyDayBars(chart: chart, currency: cur) }
        if let hours = s.hours { CompanyHoursCard(hours: hours) }
        if let live = s.live, s.trading {
            MBRow(title: live.label, subtitle: live.caption, leading: { EmptyView() }, trailing: {
                Text(live.centre).mbText(.rowFigure, color: live.hasData && live.fraction >= 0.95 ? MB.caution : MB.ink)
            })
            .mbCard()
            .accessibilityIdentifier("company-kpis")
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

    var body: some View {
        let words: (title: String, total: String) = CompanyDashboardSummary.chartWords(chart, currency: currency)
        CompanyBars(title: words.title, total: words.total, values: chart.values, labels: chart.labels, spoken: words.title + ", " + words.total)
            .accessibilityIdentifier("company-week-profit")
    }
}

struct CompanyMonthResults: View {
    var engine: GameEngine
    var company: Company

    var body: some View {
        if let month = engine.companyMonth(companyID: company.id) {
            let cur: Currency = engine.currency(for: company)
            let peak: Double = max(month.sales, month.pay, month.goods, month.rent, month.other, 1)
            VStack(alignment: .leading, spacing: MB.Space.m) {
                CompanyMonthFigure(label: "Profit, last 30 days", value: month.profit, currency: cur)
                if month.days.count > 1 {
                    MBSparkline(points: month.days, tone: month.profit < 0 ? .loss : .gain, height: 72, tinted: true)
                }
                row("Sales", month.sales, peak, cur)
                row("Pay", month.pay, peak, cur)
                row("Goods", month.goods, peak, cur)
                row("Rent and power", month.rent, peak, cur)
                if abs(month.other) >= 0.5 { row("Other costs and tax", month.other, peak, cur) }
            }
            .accessibilityIdentifier("company-month-results")
        }
    }

    private func row(_ label: String, _ value: Double, _ peak: Double, _ cur: Currency) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            HStack(alignment: .firstTextBaseline) {
                Text(label).mbText(.body, color: MB.ink)
                Spacer(minLength: MB.Space.s)
                Text(MBMoneyFormat.parts(value, currency: cur, signed: false, short: false).text).mbText(.rowFigure, color: MB.ink).monospacedDigit()
            }
            MBProgressBar(fraction: min(1, max(0, value) / peak), height: 6)
        }
        .accessibilityElement(children: .combine)
    }
}
