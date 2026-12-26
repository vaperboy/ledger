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

    static func dayLabels(_ count: Int, _ s: GameState) -> [String] {
        let now: Int = s.week * 7 + s.day
        return (0..<max(0, count)).map { (i: Int) -> String in weekdays[((now - (count - 1 - i)) % 7 + 7) % 7] }
    }

    static func chartWords(_ chart: Chart, currency: Currency, total: Double? = nil) -> (title: String, total: String) {
        let sum: Double = total ?? chart.values.reduce(0, +)
        let days: String = Figures.counted(chart.values.count, "day", "days")
        switch chart.kind {
        case .units: return ("Sold each day", ItemPriceWords.units(sum) + " in \(days)")
        case .profit: return ("Profit each day", MBMoneyFormat.parts(sum, currency: currency, signed: true, short: false).text + " in \(days)")
        case .served: return ("Served each week", ItemPriceWords.units(chart.values.last ?? 0) + " in the last 7 days")
        }
    }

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
            guard let r = ItemModels.record(co, itemID: it.id), r.model.holdsStock, !ItemModels.isMadeFresh(r) else { continue }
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
        if co.status == .open, ops?.limit.kind == .unknown { return "Just opened. Costs come before the first sales." }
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
            let labels: [String] = profits.indices.map { (i: Int) -> String in weekdays[((now - (profits.count - 1 - i)) % 7 + 7) % 7] }
            return Chart(kind: .profit, values: profits, labels: labels)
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
        let people: Int = e.state.staff(of: co).filter { (m: StaffMember) -> Bool in
            StaffIssue.worried(issue: StaffIssue.firstProblem(m), mood: e.workerProfile(companyID: co.id, employeeID: m.id)?.mood ?? "")
        }.count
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
            out.append(Issue(id: "ask\(m.id)", icon: .inbox, tone: .caution, title: m.title, sub: askLine(e, co, m), action: "Decide", target: .message(m.id)))
        }
        if setupLeft > 0 { out.append(Issue(id: "setup", icon: .document, tone: .caution, title: "\(setupLeft.countText("thing")) left before opening", sub: "Documents, premises, equipment, stock", action: "Setup", target: .setup)) }
        if co.status == .closed { out.append(Issue(id: "closed", icon: .settings, tone: .caution, title: "Closed", sub: "Nothing is sold until it opens", action: "Open", target: .settings)) }
        if !matters.isEmpty {
            let one: Bool = matters.count == 1
            out.append(Issue(id: "matters", icon: .person, tone: .caution, title: one ? matters[0].title : "\(matters.count) staff matters need you", sub: one ? matters[0].detail : "Tired staff or your manager", action: "Team", target: .tab(.team)))
        }
        if people > 0 { out.append(Issue(id: "people", icon: .team, tone: .caution, title: "\(people) \(people == 1 ? "person needs" : "people need") attention", sub: "Problems, notice, sickness or unhappy", action: "Team", target: .tab(.team))) }
        return out
    }

    static func askLine(_ e: GameEngine, _ co: Company, _ m: Message) -> String {
        if m.actionID == DayMoves.action && m.options.count >= 2 {
            let moves: [String] = m.options.prefix(2).map { (o: JSONValue) -> String in e.displayText(o["l"].string, companyID: co.id) }
            return moves[0] + " or " + moves[1] + "?"
        }
        return m.from.isEmpty || m.from == co.name || m.title.localizedCaseInsensitiveContains(m.from) ? "Waiting for your answer" : "From \(m.from)"
    }
}

struct CompanySlot<Content: View>: View {
    @ViewBuilder var content: () -> Content
    @Environment(\.mbPalette) private var palette

    var body: some View {
        content()
            .frame(width: 36, height: 36)
            .background(RoundedRectangle(cornerRadius: MB.Radius.slot, style: .continuous).fill(palette.look.well))
            .overlay(RoundedRectangle(cornerRadius: MB.Radius.slot, style: .continuous).strokeBorder(MB.hairFaint, lineWidth: MB.Stroke.hair))
    }
}
