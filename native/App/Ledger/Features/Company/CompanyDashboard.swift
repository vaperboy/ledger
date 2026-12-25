import SwiftUI
import GameCore
import Countries
import Finance
import Businesses
import Events
import Simulation

struct PageGroup<Content: View, Trailing: View>: View {
    var title: String
    var spacing: CGFloat = 0
    @ViewBuilder var trailing: () -> Trailing
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            if !title.isEmpty {
                HStack(alignment: .firstTextBaseline) {
                    Text(title).mbText(.caption, color: MB.inkFaint)
                    Spacer(minLength: MB.Space.s)
                    trailing()
                }
            }
            VStack(alignment: .leading, spacing: spacing) { content() }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension PageGroup where Trailing == EmptyView {
    init(_ title: String, @ViewBuilder content: @escaping () -> Content) {
        self.init(title: title, trailing: { EmptyView() }, content: content)
    }
}

enum CompanyRunner {
    struct Reading { var short: String; var line: String; var nobody: Bool; var title: String; var why: String }

    static func of(_ co: Company, _ e: GameEngine) -> Reading {
        if co.status != .open { return Reading(short: "", line: "", nobody: false, title: "", why: "") }
        if let mid = co.managerID {
            let name: String = e.state.people[mid]?.name ?? "its manager"
            return Reading(short: "Run by \(name)", line: "Run by \(name)", nobody: false, title: "", why: "")
        }
        if OwnerHours.crewRuns(co) { return Reading(short: "Run by its team", line: "The team covers the work", nobody: false, title: "", why: "") }
        if OwnerHours.works(co) && co.ownerHours > 0 {
            return Reading(short: "Run by you", line: "You work here, \(Int(saturating: co.ownerHours.rounded())) h a week", nobody: false, title: "", why: "")
        }
        if OwnerHours.works(co) {
            return Reading(short: "No one runs it", line: "You work here, but with no hours left for it", nobody: true,
                           title: "No one runs it", why: "Your week is full in your other companies and there is no manager")
        }
        return Reading(short: "No one runs it", line: "No manager, and you do not work here", nobody: true,
                       title: "No one runs it", why: "You do not work here and there is no manager")
    }
}

enum GapWords {
    static func title(_ lead: String, _ names: [String]) -> String {
        names.count == 1 ? "\(lead): \(names[0])" : "\(lead): \(names.count.whole) things"
    }

    static func names(_ names: [String]) -> String { names.joined(separator: ", ") }
}

struct CompanyDashboardSummary: ScreenSummary {
    enum Tone: Equatable, Sendable { case loss, caution }

    enum Target: Equatable, Sendable {
        case ops(OpsPart)
        case tab(CompanyTab)
        case page(CompanyLanding)
        case results
        case settings
        case message(Int)
        case setup
        case hire
    }

    struct Issue: Equatable, Sendable, Identifiable {
        var id: String
        var icon: MBIcon
        var tone: Tone
        var title: String
        var sub: String
        var action: String
        var target: Target
    }

    struct Offer: Equatable, Sendable {
        var title: String
        var detail: String
        var accept: String
    }

    struct Live: Equatable, Sendable {
        var label: String
        var centre: String
        var caption: String
        var fraction: Double
        var hasData: Bool
    }

    struct Seller: Equatable, Sendable, Identifiable {
        var id: String
        var name: String
        var recentUnits: Double
        var recentRevenue: Double
        var status: String
    }

    struct Chart: Equatable, Sendable {
        enum Kind: Equatable, Sendable { case units, profit, served }
        var kind: Kind
        var values: [Double]
        var labels: [String]
    }

    var status: CompanyStatus
    var verdict: String
    var dayProfits: [Double]
    var live: Live?
    var stockDays: Double?
    var staffByHour: [Int]
    var staffTotal: Int
    var rating: Double?
    var reviews: Int
    var issues: [Issue]
    var offer: Offer?
    var sellers: [Seller]
    var sellsServices: Bool
    var month: Double? = nil
    var reason: String = ""
    var chart: Chart? = nil
    var hours: CustomerHours? = nil
    var places: StaffingPlan.Places? = nil
    var growth: StoreGrowth? = nil

    var today: Double? { dayProfits.last }
    var yesterday: Double? { dayProfits.count >= 2 ? dayProfits[dayProfits.count - 2] : nil }
    var week: [Double] { Array(dayProfits.suffix(7)) }
    var trading: Bool { status == .open || status == .closed }

    static func make(_ e: GameEngine, companyID: Int, team: TeamOverview? = nil) -> CompanyDashboardSummary {
        guard let co = e.state.company(companyID) else {
            return CompanyDashboardSummary(status: .bust, verdict: "", dayProfits: [], live: nil, stockDays: nil, staffByHour: [], staffTotal: 0, rating: nil,
                                           reviews: 0, issues: [], offer: nil, sellers: [], sellsServices: false)
        }
        let h: CompanyHealth = e.companyHealth(co)
        let ops: OperationsFigures? = e.operationsFigures(companyID: co.id)
        let gauge: TradeGauge? = e.tradeGauge(companyID: co.id)
        let scene: WorldScene? = e.worldScene(companyID: co.id)
        let review: ReviewSummary = e.reviewSummary(co, limit: 1)
        let items: [SalesItem] = e.salesItems(companyID: co.id)
        var held = 0.0
        var pace = 0.0
        var stocked = false
        for it in items {
            guard let r = ItemModels.record(co, itemID: it.id), r.model.holdsStock else { continue }
            stocked = true
            held += Double(max(0, r.stock))
            pace += max(0, it.weeklyUnits)
        }
        let sellers: [Seller] = e.topSellers(companyID: co.id, limit: 3)
            .map { (it: SalesItem) -> Seller in
                Seller(id: it.id, name: it.name, recentUnits: it.recentUnits, recentRevenue: it.recentRevenue,
                       status: ItemModels.statusWord(ItemModels.record(co, itemID: it.id), it))
            }
        let offer: Offer? = e.dayOffer.flatMap { (o: DayOffer) -> Offer? in
            o.companyID == co.id ? Offer(title: o.title, detail: [o.detail, e.dayOfferDaysLeft.map { (days: Int) -> String in DayOffer.endWords(daysLeft: days) + "." } ?? ""].joined(separator: " "), accept: o.acceptWords(e.currency(for: co))) : nil
        }
        return CompanyDashboardSummary(
            status: co.status,
            verdict: verdict(co),
            dayProfits: e.companyDayProfits(companyID: co.id),
            live: gauge.map { (g: TradeGauge) -> Live in Live(label: g.label, centre: g.centre, caption: g.caption, fraction: g.fraction, hasData: g.hasData) },
            stockDays: stocked && pace > 0.05 ? held / pace * 7 : nil,
            staffByHour: scene?.staffByHour ?? [],
            staffTotal: scene?.staffTotal ?? 0,
            rating: review.enough ? review.rating : nil,
            reviews: review.count,
            issues: issues(e, co, h, ops, team: team),
            offer: offer,
            sellers: sellers,
            sellsServices: !items.isEmpty && items.allSatisfy { (i: SalesItem) -> Bool in i.isService },
            month: e.businessResults(companyID: co.id)?.lastThirtyDays.estimatedProfit,
            reason: reason(co, h, ops),
            chart: chart(e, co, ops),
            hours: e.customerHours(companyID: co.id),
            places: e.staffPlaces(companyID: co.id),
            growth: e.readyToGrow(companyID: co.id))
    }

    private static let weekdays: [String] = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]

    private static func reason(_ co: Company, _ h: CompanyHealth, _ ops: OperationsFigures?) -> String {
        let closed: String = verdict(co)
        if !closed.isEmpty { return closed }
        let limit: String = ops?.limit.text ?? ""
        return limit.isEmpty ? h.healthReason : limit
    }

    private static func chart(_ e: GameEngine, _ co: Company, _ ops: OperationsFigures?) -> Chart? {
        let now: Int = e.state.week * 7 + e.state.day
        var units: [Double] = []
        var days: [String] = []
        for back in stride(from: 7, through: 0, by: -1) where now - back >= 0 {
            let stamp: Int = now - back
            let row: JSONValue = DailyTrade.soldOn(co, week: stamp / 7, day: stamp % 7)
            if row.isNull { continue }
            units.append(row["u"].double)
            days.append(weekdays[stamp % 7])
        }
        if units.count >= 2 && units.contains(where: { (u: Double) -> Bool in u > 0 }) {
            return Chart(kind: .units, values: Array(units.suffix(7)), labels: Array(days.suffix(7)))
        }
        let profits: [Double] = Array(e.companyDayProfits(companyID: co.id).suffix(7))
        if profits.count >= 2 {
            return Chart(kind: .profit, values: profits, labels: profits.indices.map { (i: Int) -> String in "\(i + 1)" })
        }
        let weeks: [OperationsFigures.Week] = Array((ops?.weeks ?? []).suffix(8))
        if weeks.count >= 2 {
            return Chart(kind: .served, values: weeks.map { (w: OperationsFigures.Week) -> Double in w.served },
                         labels: weeks.map { (w: OperationsFigures.Week) -> String in "\(w.week + 1)" })
        }
        return nil
    }

    private static func verdict(_ co: Company) -> String {
        switch co.status {
        case .setup: return "Not open yet: finish the setup to start trading"
        case .closed: return "Closed for now: rent and part of the wages still run"
        case .sold: return "No longer yours"
        case .bust: return "Shut down"
        default: return ""
        }
    }

    private static func issues(_ e: GameEngine, _ co: Company, _ h: CompanyHealth, _ ops: OperationsFigures?, team: TeamOverview?) -> [Issue] {
        var out: [Issue] = []
        let short: LineStaffShortage? = e.lineStaffShortage(companyID: co.id)
        if let short {
            let title: String = short.stopped == 1 ? "A production line is short of staff" : "\(short.stopped) production lines are short of staff"
            let sub: String = "Not enough staff. \(short.missing) more needed: \(short.roleName.lowercased())"
            out.append(Issue(id: "line-staff", icon: .warning, tone: .loss, title: title, sub: sub, action: "Hire", target: .hire))
        }
        let lastWeek: OperationsFigures.Week? = ops?.weeks.last
        if short == nil, co.status == .open, let w = lastWeek, w.capacity <= 0, w.demand > 0 {
            let label: String = h.bottleneck ?? ""
            let machine: Bool = label.localizedCaseInsensitiveContains("repair") || label.localizedCaseInsensitiveContains("broken")
            let limit: String = label.isEmpty ? "Staff or equipment is missing: nothing comes in"
                : machine ? "\(label) stopped the work" : "No \(label.lowercased()) to serve them: hire one or work the role yourself"
            let target: Target = machine ? .ops(.equipment) : (label.isEmpty ? .page(.run) : .tab(.team))
            out.append(Issue(id: "nocap", icon: machine ? .wrench : .warning, tone: .loss, title: "Served no one in the last 7 days",
                             sub: "\(Int(saturating: w.demand.rounded())) customers wanted to buy. " + limit,
                             action: machine ? "Equipment" : (label.isEmpty ? "Manage" : "Team"), target: target))
        }
        let asks = e.state.messages.filter { $0.companyID == co.id && $0.status == "open" }.sorted { $0.week > $1.week }
        let people = e.state.staff(of: co).filter { !$0.value("flag").isNull || $0.noticeWeeks > 0 || $0.sickUntilWeek != nil }.count
        let matters = (team ?? e.teamOverview()).issues.filter { $0.companyID == co.id && $0.needsOwner && [.tired, .managerLeaving, .managerWeak].contains($0.kind) }
        let runner: CompanyRunner.Reading = CompanyRunner.of(co, e)
        let setupLeft = co.status == .setup ? e.openingChecklist(companyID: co.id).filter { !$0.isDone }.count : 0
        let behind = co.int("supCut") > 0
        if behind { out.append(Issue(id: "behind", icon: .warning, tone: .loss, title: "Behind on payments", sub: "Suppliers", action: "Results", target: .results)) }
        let gaps: CompanyGaps = e.companyGaps(companyID: co.id)
        if !gaps.requiredLicences.isEmpty {
            out.append(Issue(id: "licences", icon: .licence, tone: .loss, title: GapWords.title("Licence needed", gaps.requiredLicences),
                             sub: GapWords.names(gaps.requiredLicences), action: "Licences", target: .ops(.licences)))
        }
        if !gaps.requiredEquipment.isEmpty {
            out.append(Issue(id: "equipment", icon: .wrench, tone: .loss, title: GapWords.title("Equipment needed", gaps.requiredEquipment),
                             sub: GapWords.names(gaps.requiredEquipment), action: "Equipment", target: .ops(.equipment)))
        }
        if short == nil, runner.nobody { out.append(Issue(id: "nobody", icon: .person, tone: .loss, title: runner.title, sub: runner.why, action: "Team", target: .tab(.team))) }
        for m in asks.prefix(3) {
            out.append(Issue(id: "ask\(m.id)", icon: .inbox, tone: .caution, title: m.title, sub: m.from.isEmpty ? "Waiting for your answer" : "From \(m.from)", action: "Decide", target: .message(m.id)))
        }
        if setupLeft > 0 { out.append(Issue(id: "setup", icon: .document, tone: .caution, title: "\(setupLeft.countText("thing")) left before opening", sub: "Documents, premises, equipment, stock", action: "Setup", target: .setup)) }
        if co.status == .closed { out.append(Issue(id: "closed", icon: .settings, tone: .caution, title: "Closed", sub: "Reopen it or close down for good", action: "Settings", target: .settings)) }
        if !matters.isEmpty {
            let one: Bool = matters.count == 1
            out.append(Issue(id: "matters", icon: .person, tone: .caution, title: one ? matters[0].title : "\(matters.count) staff matters need you", sub: one ? matters[0].detail : "Tired staff or your manager", action: "Team", target: .tab(.team)))
        }
        if people > 0 { out.append(Issue(id: "people", icon: .team, tone: .caution, title: "\(people) \(people == 1 ? "person needs" : "people need") attention", sub: "Problems, notice or sickness", action: "Team", target: .tab(.team))) }
        return out
    }
}

struct CompanyDashboard: View {
    @Environment(\.mbTabActive) var tabActive
    @Environment(GameStore.self) var store
    @Environment(\.mbAmbient) private var ambient
    var engine: GameEngine
    var company: Company
    var openPage: (CompanyLanding) -> Void = { _ in }
    var openTab: (CompanyTab) -> Void = { _ in }
    var openOps: (OpsPart) -> Void = { _ in }

    @Environment(\.mbAccent) private var companyAccent
    @Environment(\.dynamicTypeSize) private var type

    private var accent: Color { companyAccent.color }

    var body: some View {
        let co = company
        let id: Int = co.id
        let s: CompanyDashboardSummary = store.refreshedSummary("coDashboard\(id)", live: tabActive) { CompanyDashboardSummary.make($0, companyID: id) }
            ?? CompanyDashboardSummary.make(engine, companyID: id)
        let cur: Currency = engine.currency(for: co)
        VStack(alignment: .leading, spacing: MB.Space.gutter) {
            if s.status == .sold || s.status == .bust {
                verdictCard(s.verdict)
            } else {
                month(s, cur)
                if let hours = s.hours {
                    CompanyHoursCard(hours: hours)
                } else if let chart = s.chart {
                    chartCard(chart, cur)
                }
                strip(s, cur)
                urgent(s, cur)
                if let growth = s.growth { grow(growth) }
                facts(s)
                needs(s)
                if s.status == .open { CompanyComplaints(engine: engine, company: co) }
                if !s.sellers.isEmpty { products(s, cur) }
            }
        }
        .onChange(of: s.issues.first?.id) { (old: String?, new: String?) in
            if old != nil && new == nil && s.status == .open { MBHaptics.play(.outcomeGood) }
        }
    }

    private func month(_ s: CompanyDashboardSummary, _ cur: Currency) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .bottom, spacing: MB.Space.m) {
                    monthFigure(s, cur)
                    Spacer(minLength: MB.Space.s)
                    headline(s, cur, .trailing)
                }
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    monthFigure(s, cur)
                    headline(s, cur, .leading)
                }
            }
            if !s.reason.isEmpty {
                Text(s.reason).mbText(.body, color: MB.ink).fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func monthFigure(_ s: CompanyDashboardSummary, _ cur: Currency) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Last 30 days").mbText(.body, color: MB.inkSoft)
            Text(s.month.map { (v: Double) -> String in shown(v, cur) } ?? "\u{2013}")
                .mbText(.dashFigure, color: s.month.map { (v: Double) -> Color in tone(v) } ?? MB.inkSoft)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("company-month")
    }

    @ViewBuilder private func urgent(_ s: CompanyDashboardSummary, _ cur: Currency) -> some View {
        if let offer = s.offer {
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
        } else if let issue = s.issues.first {
            CompanyAlertCard(text: issue.title, detail: issue.sub) {
                Button(issue.action) { MBHaptics.play(.tick); run(issue.target) }
                    .buttonStyle(CompanyAlertButtonStyle())
                    .accessibilityIdentifier("company-needs-" + issue.id)
            }
        }
    }

    private func grow(_ growth: StoreGrowth) -> some View {
        Button { MBHaptics.play(.tick); run(.ops(.premises)) } label: {
            MBRow(title: "Ready to grow", subtitle: "\(growth.turnedAwayPerDay) people a day are turned away. You can pay for a second place.", chevron: true, leading: {
                CompanySlot { MBIconView(.check, size: MB.Icon.s, color: MB.gain) }
            }, trailing: { EmptyView() })
        }
        .buttonStyle(MBRowButtonStyle())
        .mbCard()
        .accessibilityIdentifier("company-ready-to-grow")
    }

    private func chartCard(_ chart: CompanyDashboardSummary.Chart, _ cur: Currency) -> some View {
        let sum: Double = chart.values.reduce(0, +)
        let title: String
        let total: String
        switch chart.kind {
        case .units:
            title = "Sold each day"
            total = ItemPriceWords.units(sum) + " in \(Figures.counted(chart.values.count, "day", "days"))"
        case .profit:
            title = "Profit each day"
            total = shown(sum, cur)
        case .served:
            title = "Served each week"
            total = ItemPriceWords.units(chart.values.last ?? 0) + " in the last 7 days"
        }
        return CompanyBars(title: title, total: total, values: chart.values, labels: chart.labels, spoken: title + ", " + total)
            .accessibilityIdentifier("company-week-profit")
    }

    private func tone(_ v: Double) -> Color { v > 0.5 ? MB.gain : (v < -0.5 ? MB.loss : MB.inkSoft) }

    private func signed(_ v: Double, _ cur: Currency) -> String {
        MBMoneyFormat.parts(v, currency: cur, signed: true, short: false).spoken
    }

    private func shown(_ v: Double, _ cur: Currency) -> String {
        MBMoneyFormat.parts(v, currency: cur, signed: true, short: false).text
    }

    private func verdictCard(_ text: String) -> some View {
        Text(text).mbText(.name, color: MB.inkSoft)
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
    }

    private func headline(_ s: CompanyDashboardSummary, _ cur: Currency, _ alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: MB.Space.xxs) {
            Text("Today, estimated").mbText(.caption, color: MB.inkSoft)
            if let today = s.today {
                MBRollingFigure(value: today, currency: cur, role: .cardFigure, kind: .change, tint: tone(today), feedback: false)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                if let before = s.yesterday {
                    Text(shown(today - before, cur) + " vs yesterday").mbText(.caption, color: MB.inkSoft)
                }
            } else {
                Text("after the first trading day").mbText(.caption, color: MB.inkSoft)
            }
        }
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(headlineSpoken(s, cur))
        .accessibilityIdentifier("company-made-today")
    }

    private func headlineSpoken(_ s: CompanyDashboardSummary, _ cur: Currency) -> String {
        guard let today = s.today else { return "Estimated profit today: shows after the first trading day" }
        var text: String = "Estimated profit today " + signed(today, cur)
        if let before = s.yesterday { text += ", " + signed(today - before, cur) + " versus yesterday" }
        return text
    }

    private struct Tile: Identifiable {
        var id: String
        var label: String
        var value: String
        var sub: String
        var tint: Color
    }

    private func tiles(_ s: CompanyDashboardSummary) -> [Tile] {
        var out: [Tile] = []
        if let l = s.live, s.trading {
            out.append(Tile(id: "live", label: l.label, value: l.centre, sub: l.caption,
                            tint: l.hasData && l.fraction >= 0.95 ? MB.caution : MB.ink))
        }
        if let d = s.stockDays {
            let text: String = d < 1 ? "Under a day" : (d >= 99 ? "99+ days" : d < 1.05 ? "1 day" : NumberStyle.home.number(d, decimals: d < 10 ? 1 : 0) + " days")
            out.append(Tile(id: "stock", label: "Stock left", value: text, sub: "at this week's pace", tint: d < 2 ? MB.caution : MB.ink))
        }
        if s.staffTotal > 0, s.staffByHour.count == 24 {
            let hour: Int = min(23, max(0, ambient.phase.clockHour))
            let on: Int = s.staffByHour[hour]
            out.append(Tile(id: "staff", label: "On shift", value: "\(on) of \(s.staffTotal)", sub: on == 0 ? "no one at this hour" : "working now", tint: MB.ink))
        }
        return out
    }

    @ViewBuilder private func strip(_ s: CompanyDashboardSummary, _ cur: Currency) -> some View {
        let all: [Tile] = tiles(s)
        if !all.isEmpty {
            let one = GridItem(.flexible(), spacing: MB.Space.m, alignment: .topLeading)
            LazyVGrid(columns: Array(repeating: one, count: type.isAccessibilitySize ? 1 : all.count), alignment: .leading, spacing: MB.Space.m) {
                ForEach(all) { (t: Tile) in kpi(t).frame(maxWidth: .infinity, alignment: .leading) }
            }
            .padding(MB.Space.l)
            .background(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).fill(MB.well))
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("company-kpis")
        }
    }

    private func kpi(_ t: Tile) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(t.label).mbText(.caption, color: MB.inkSoft)
            Text(t.value).mbText(.cardFigure, color: t.tint)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(t.sub).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func facts(_ s: CompanyDashboardSummary) -> some View {
        if s.trading {
            VStack(spacing: 0) {
                if let p = s.places {
                    factRow("team", .team, "Team", CompanyPlaceWords.filled(p), p.open.isEmpty ? MB.inkSoft : MB.caution) { run(.tab(.team)) }
                }
                if let rating = s.rating {
                    if s.places != nil { MBHairline() }
                    factRow("customers", .person, "Customers",
                            rating.oneDecimal + " of 5, " + s.reviews.countText("review"), MB.inkSoft) { run(.page(.customers)) }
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

    @ViewBuilder private func needs(_ s: CompanyDashboardSummary) -> some View {
        let rest: [CompanyDashboardSummary.Issue] = s.offer == nil ? Array(s.issues.dropFirst()) : s.issues
        if s.issues.isEmpty && s.offer == nil {
            HStack(spacing: MB.Space.s) {
                MBIconView(.check, size: MB.Icon.m, color: MB.gain)
                Text("Nothing waits for you.").mbText(.body, color: MB.inkSoft)
                Spacer(minLength: 0)
            }
            .mbCard()
            .accessibilityIdentifier("company-all-clear")
        } else if !rest.isEmpty {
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
        let color: Color = i.tone == .loss ? MB.loss : MB.caution
        return Button { MBHaptics.play(.tick); run(i.target) } label: {
            MBRow(title: i.title, subtitle: i.sub, leading: {
                CompanySlot { MBIconView(i.icon, size: MB.Icon.s, color: color) }
            }, trailing: {
                Text(i.action).mbText(.caption, color: accent)
            })
            .contentShape(Rectangle())
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier("company-needs-" + i.id)
    }

    private func products(_ s: CompanyDashboardSummary, _ cur: Currency) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(alignment: .firstTextBaseline) {
                Text(s.sellsServices ? "Top services" : "Top sellers").mbText(.overline, color: MB.inkSoft)
                Spacer(minLength: MB.Space.s)
                Button { MBHaptics.play(.select); openTab(.sales) } label: {
                    Text("All").mbText(.caption, color: accent)
                }
                .buttonStyle(MBPressStyle())
                .accessibilityIdentifier("company-products-all")
            }
            VStack(spacing: 0) {
                ForEach(Array(s.sellers.enumerated()), id: \.element.id) { (n: Int, p: CompanyDashboardSummary.Seller) in
                    if n > 0 { MBHairline().padding(.leading, MBRowMetrics.separatorInset) }
                    sellerRow(n, p, cur)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func sellerRow(_ n: Int, _ p: CompanyDashboardSummary.Seller, _ cur: Currency) -> some View {
        let sold: String = p.recentUnits > 0 ? ItemPriceWords.units(p.recentUnits) + " sold" : "none sold yet"
        return Button { MBHaptics.play(.select); openTab(.sales) } label: {
            MBRow(title: p.name, subtitle: [sold, p.status].joined(separator: " \u{00B7} "), leading: {
                CompanySlot { Text("\(n + 1)").mbText(.rowFigure, color: n == 0 ? accent : MB.inkSoft) }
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

    private func run(_ target: CompanyDashboardSummary.Target) {
        switch target {
        case .ops(let p): openOps(p)
        case .tab(let t):
            guard CompanyDetailView.availableSections(company, engine).contains(.staff) else { return }
            openTab(t)
        case .page(let p):
            guard CompanyDetailView.availableSections(company, engine).contains(.operations) else { return }
            openPage(p)
        case .results: openTab(.results)
        case .hire: store.push(.hire(company.id))
        case .settings: store.push(.companySettings(company.id))
        case .message(let id): store.openMessage(id)
        case .setup:
            guard CompanyDetailView.availableSections(company, engine).contains(.setup) else { return }
            store.openCompany(company.id, section: .setup)
        }
    }
}

struct CompanySlot<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .frame(width: 36, height: 36)
            .background(RoundedRectangle(cornerRadius: MB.Radius.slot, style: .continuous).fill(MB.well))
            .overlay(RoundedRectangle(cornerRadius: MB.Radius.slot, style: .continuous).strokeBorder(MB.hairFaint, lineWidth: MB.Stroke.hair))
    }
}
