import Foundation
import GameCore
import Finance
import Countries
import Businesses

public struct DayReportCompany: Equatable, Sendable, Identifiable {
    public var id: Int
    public var name: String
    public var currencyCode: String
    public var units: Int
    public var sales: Double
    public var profit: Double
    public var cashChange: Double

    public var costs: Double { max(0, sales - profit) }
}

public struct DayReportItem: Equatable, Sendable, Identifiable {
    public var id: String
    public var label: String
    public var quantity: Int
    public var amount: Double
}

public struct DayReportBusinessLine: Equatable, Sendable, Identifiable {
    public var id: Int
    public var name: String
    public var currencyCode: String
    public var amount: Double
    public var homeAmount: Double
    public var items: [DayReportItem]
    public var reason: String?

    public init(id: Int, name: String, currencyCode: String, amount: Double, homeAmount: Double, items: [DayReportItem], reason: String?) {
        self.id = id
        self.name = name
        self.currencyCode = currencyCode
        self.amount = amount
        self.homeAmount = homeAmount
        self.items = items
        self.reason = reason
    }
}

public struct DayReportLine: Equatable, Sendable, Identifiable {
    public var id: String
    public var label: String
    public var amount: Double
    public var countsInResult: Bool
    public var businesses: [DayReportBusinessLine]
    public var note: String?

    public init(id: String, label: String, amount: Double, countsInResult: Bool, businesses: [DayReportBusinessLine], note: String? = nil) {
        self.id = id
        self.label = label
        self.amount = amount
        self.countsInResult = countsInResult
        self.businesses = businesses
        self.note = note
    }
}

public struct DayReportReason: Equatable, Sendable, Identifiable {
    public var id: Int
    public var company: String
    public var text: String
    public var missedSales: Double?
}

public struct DayOwnLine: Equatable, Sendable, Identifiable {
    public var id: String
    public var text: String
    public var good: Bool
}

public struct DayReportRival: Equatable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var owner: String
    public var market: String
    public var priceLevel: Int
    public var placeID: String
}

public struct DayBefore: Equatable, Sendable {
    public var profit: Double
    public var change: Double
    public var weekday: String

    public init(profit: Double, change: Double, weekday: String) {
        self.profit = profit
        self.change = change
        self.weekday = weekday
    }
}

public struct DayProfit: Equatable, Sendable {
    public var weekday: String
    public var profit: Double

    public init(weekday: String, profit: Double) {
        self.weekday = weekday
        self.profit = profit
    }
}

public struct DayReport: Equatable, Sendable {
    public var week: Int
    public var day: Int
    public var dateLabel: String
    public var weekdayDate: String
    public var currencyCode: String
    public var sales: Double
    public var profit: Double
    public var lines: [DayReportLine]
    public var moneyIn: Double
    public var moneyOut: Double
    public var cashChange: Double
    public var netWorthChange: Double
    public var cashEnd: Double
    public var units: Int
    public var companies: [DayReportCompany]
    public var good: [String]
    public var bad: [String]
    public var notes: [String]
    public var messages: [String]
    public var handled: [String]
    public var waiting: [String]
    public var missed: [DayReportReason] = []
    public var cashMoves: [DayReportItem] = []
    public var recentProfits: [Double] = []
    public var recentDays: [DayProfit] = []
    public var dayBefore: DayBefore? = nil
    public var nextStep: DayNextStep? = nil
    public var why: DayWhy? = nil
    public var win: DayWin? = nil
    public var nextDay: NextDayPromise? = nil
    public var yours: [DayOwnLine] = []
    public var rivals: [DayReportRival] = []

    public var costs: Double { max(0, sales - profit) }
    public var resultLines: [DayReportLine] { lines.filter(\.countsInResult) }
}

public extension GameEngine {
    static let recentDays = 7
    private static let dayProfitKey = "dayProfit"

    var recentDayProfits: [Double] {
        (state.rest[Self.dayProfitKey]?.array ?? []).map { $0["p"].double }
    }

    var recentDayList: [DayProfit] {
        (state.rest[Self.dayProfitKey]?.array ?? []).map { (v: JSONValue) -> DayProfit in
            DayProfit(weekday: Self.weekdayName(day: v["d"].int), profit: v["p"].double)
        }
    }

    var dayBefore: DayBefore? {
        let kept: [JSONValue] = state.rest[Self.dayProfitKey]?.array ?? []
        guard let last = kept.last,
              let before = kept.dropLast().last(where: { $0["d"].int == last["d"].int - 1 }) else { return nil }
        let was: Double = before["p"].double
        return DayBefore(profit: was, change: last["p"].double - was, weekday: Self.weekdayName(day: before["d"].int))
    }

    static func weekdayName(day: Int) -> String {
        weekdayNames[GameCalendar.date(week: day / 7, dayOffset: day % 7).weekday]
    }

    mutating func dayReportKept(from before: GameEngine, fresh: [Message]) -> DayReport {
        var report: DayReport = dayReport(from: before, fresh: fresh)
        dayPayoff(report: &report)
        report.yours = dayOwnLines()
        if !FirstSale.happened(before.state) && FirstSale.happened(state) { report.why = DayWhy(text: "Your first sale.") }
        let today: Int = state.week * 7 + state.day
        var kept: [JSONValue] = (state.rest[Self.dayProfitKey]?.array ?? []).filter { $0["d"].int < today && $0["d"].int > today - Self.recentDays }
        kept.append(.object(["d": .number(Double(today)), "p": .number(report.profit)]))
        update { s, _, _ in s.rest[Self.dayProfitKey] = .array(kept) }
        report.recentProfits = kept.map { $0["p"].double }
        report.recentDays = recentDayList
        report.dayBefore = dayBefore
        report.nextStep = dayNextStep()
        report.nextDay = nextDayPromise()
        report.rivals = dayRivals()
        return report
    }

    func dayOwnLines() -> [DayOwnLine] {
        guard let result = DayLoop.result(state), result.week == state.week, result.day == state.day else { return [] }
        var out: [DayOwnLine] = result.effects.map { DayOwnLine(id: "move\($0.companyID)", text: $0.line, good: $0.good) }
        for drop in result.drops {
            switch drop {
            case .customer(let v): out.append(DayOwnLine(id: "visit\(v.companyID)", text: "\(v.company): \(v.line)", good: v.money >= 0))
            case .gold(let amount, _): out.append(DayOwnLine(id: "gold", text: "You found \(amount) gold.", good: true))
            case .box: out.append(DayOwnLine(id: "box", text: "You found a box.", good: true))
            case .offer: break
            }
        }
        if result.xp > 0 {
            let info = PlayerLevel.info(state)
            let left = PlayerLevel.threshold(info.level + 1) - info.xp
            out.append(DayOwnLine(id: "xp", text: left > 0 ? "+\(result.xp) XP. \(left) more for level \(info.level + 1)." : "+\(result.xp) XP.", good: true))
        }
        return out
    }

    func dayRivals() -> [DayReportRival] {
        var seen: Set<String> = []
        return state.companies.filter { $0.status == .open && $0.type != "club" }.flatMap { (co: Company) -> [DayReportRival] in
            guard seen.insert(Competitors.key(co)).inserted else { return [] }
            let market = tradeName(co) + " in " + cityName(co)
            return Competitors.members(state, for: co).map { r in
                DayReportRival(id: Competitors.key(co) + "|" + r.playerID + "|" + r.companyName, name: r.companyName, owner: r.ownerName,
                               market: market, priceLevel: Competitors.priceLevel(r), placeID: r.placeID)
            }
        }
    }

    func dayReport(from before: GameEngine, fresh: [Message]) -> DayReport {
        let home: Currency = homeCurrency
        let earlier: [Int: Company] = Dictionary(before.state.companies.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var sales = 0.0
        var profit = 0.0
        var companies: [DayReportCompany] = []
        var perLine: [String: [DayReportBusinessLine]] = [:]
        var tax: [DayReportBusinessLine] = []
        var missed: [DayReportReason] = []
        for co in state.companies {
            let past: Company? = earlier[co.id]
            guard co.status.isLive || past != nil else { continue }
            var delta: [String: Double] = [:]
            for (k, v) in co.activity.total { delta[k] = v - (past?.activity.total[k] ?? 0) }
            let facts: GameState.DayCompanyFacts? = state.transient.dayFacts[co.id]
            let booked = ReportPnL(booksDelta: delta)
            let cashChange: Double = state.cash - before.state.cash
            let sold: JSONValue = DailyTrade.soldOn(co, week: state.week, day: state.day)
            let units: Int = sold.isNull ? 0 : Int(saturating: sold["u"].double.rounded())
            let revenue: Double = sold.isNull ? 0 : sold["r"].double
            let made: Double = facts?.made ?? booked.profitBeforeTax
            if booked.isEmpty && abs(cashChange) < 0.005 && units == 0 && abs(made) < 0.005 && !co.status.isLive { continue }
            let cur: Currency = currency(for: co)
            let rate: Double = cur.rate / max(home.rate, 0.000001)
            companies.append(DayReportCompany(id: co.id, name: co.name, currencyCode: cur.country.currencyCode,
                                              units: units, sales: revenue, profit: made, cashChange: cashChange))
            sales += revenue * rate
            profit += made * rate
            if let text = lostCustomersReason(co, facts: facts) {
                missed.append(DayReportReason(id: co.id, company: co.name, text: text,
                                              missedSales: missedSales(facts: facts, units: units, revenue: revenue).map { $0 * rate }))
            }
            let amounts: [String: [DayReportItem]] = moneyLines(co, facts: facts, booked: delta, soldRevenue: revenue, made: made)
            for (id, items) in amounts {
                let amount: Double = items.reduce(0) { $0 + $1.amount }
                guard abs(amount) >= 0.005 else { continue }
                perLine[id, default: []].append(DayReportBusinessLine(
                    id: co.id, name: co.name, currencyCode: cur.country.currencyCode, amount: amount, homeAmount: amount * rate,
                    items: items, reason: id == "revenue" ? lostCustomersReason(co, facts: facts) : nil))
            }
            let setAside: Double = facts?.booked["tax"] ?? delta["tax"] ?? 0
            if setAside > 0.005 {
                tax.append(DayReportBusinessLine(id: co.id, name: co.name, currencyCode: cur.country.currencyCode, amount: -setAside,
                                                 homeAmount: -setAside * rate,
                                                 items: [DayReportItem(id: "tax-\(co.id)", label: "Tax on today's profit, kept back for the tax bill", quantity: 1, amount: -setAside)], reason: nil))
            }
        }
        var lines: [DayReportLine] = Self.dayLineOrder.compactMap { (entry: (id: String, label: String)) -> DayReportLine? in
            guard let businesses = perLine[entry.id], !businesses.isEmpty else { return nil }
            return DayReportLine(id: entry.id, label: entry.label, amount: businesses.reduce(0) { $0 + $1.homeAmount }, countsInResult: true, businesses: businesses, note: Self.dayLineNotes[entry.id])
        }
        let contracts: [DayReportBusinessLine] = state.paymentContracts.filter { $0.paidOnDay == state.contractDay }.map {
            DayReportBusinessLine(id: $0.id, name: $0.title, currencyCode: home.country.currencyCode, amount: -$0.paidThatDay, homeAmount: -$0.paidThatDay, items: [Self.contractItem($0)], reason: nil)
        }
        if !contracts.isEmpty {
            lines.append(DayReportLine(id: "contracts", label: "Contract payments", amount: contracts.reduce(0) { $0 + $1.homeAmount }, countsInResult: false, businesses: contracts))
        }
        if !tax.isEmpty {
            lines.append(DayReportLine(id: "tax", label: "Tax set aside", amount: tax.reduce(0) { $0 + $1.homeAmount }, countsInResult: false, businesses: tax))
        }
        let added = TaxBills.record(state).added - TaxBills.record(before.state).added
        if abs(added) >= 0.5 {
            let entry = DayReportBusinessLine(id: 0, name: "Your tax", currencyCode: home.country.currencyCode, amount: -added, homeAmount: -added,
                                              items: [DayReportItem(id: "taxbill-item", label: "Tax you now owe, paid when the bill is due", quantity: 1, amount: -added)], reason: nil)
            lines.append(DayReportLine(id: "taxbill", label: "Added to your tax bill", amount: -added, countsInResult: false, businesses: [entry]))
        }
        let firstDay: Bool = before.isBeforeFirstTradingDay
        let cashBeforeDay: Double = firstDay ? before.state.cash : before.dayHistory.cash.last ?? (dayHistory.cash.last ?? 0)
        let moved = cashMoved(since: before.cashByEntity())
        let feed: [Message] = state.feedToday()
        let nwBefore: Double = firstDay ? before.netWorth.total : before.dayHistory.netWorth.last ?? netWorth.total
        let owner: [Message] = fresh.filter { $0.list == .inbox && $0.isOwnerAddressed && $0.status != "open" }
        return DayReport(
            week: state.week, day: state.day, dateLabel: GameCalendar.dateString(week: state.week, dayOffset: state.day),
            weekdayDate: Self.weekdayDate(week: state.week, day: state.day),
            currencyCode: home.country.currencyCode, sales: sales, profit: profit, lines: lines,
            moneyIn: moved.moneyIn, moneyOut: moved.moneyOut,
            cashChange: state.cash - cashBeforeDay,
            netWorthChange: netWorth.total - nwBefore,
            cashEnd: state.cash,
            units: companies.reduce(0) { $0 + $1.units },
            companies: companies,
            good: feed.filter { $0.tone == "good" }.map(\.title),
            bad: feed.filter { $0.tone == "bad" }.map(\.title),
            notes: feed.filter { $0.tone != "good" && $0.tone != "bad" }.map(\.title),
            messages: owner.map(\.title).filter { !$0.isEmpty },
            handled: fresh.filter { !$0.handledBy.isEmpty }.map { "\($0.handledBy): \($0.title)" },
            waiting: openDecisions.map(\.title).filter { !$0.isEmpty },
            missed: missed.sorted { ($0.missedSales ?? 0) > ($1.missedSales ?? 0) },
            cashMoves: dayCashMoves(total: state.cash - cashBeforeDay))
    }

    static func contractItem(_ c: PaymentContract) -> DayReportItem {
        let left: String = c.isOpen ? ", \(c.daysLeft) \(c.daysLeft == 1 ? "day" : "days") left" : ", now paid off"
        return DayReportItem(id: "contract-\(c.id)", label: "Paid to \(c.sellerName)\(left)", quantity: 1, amount: -c.paidThatDay)
    }

    func dayCashMoves(total: Double) -> [DayReportItem] {
        let several: Bool = state.companies.filter { $0.status.isLive }.count > 1
        var sums: [(label: String, amount: Double)] = []
        for move in state.transient.cashOfDay + state.transient.cashSinceDayEnd {
            var label: String = move.name.isEmpty ? "Other payments" : move.name
            if several, let id = move.companyID, let co = state.company(id) { label += " \u{00B7} " + co.name }
            if let k = sums.firstIndex(where: { $0.label == label }) { sums[k].amount += move.amount }
            else { sums.append((label, move.amount)) }
        }
        let rest: Double = total - sums.reduce(0) { $0 + $1.amount }
        if abs(rest) >= 0.5 { sums.append(("Other money moved", rest)) }
        return sums.filter { abs($0.amount) >= 0.5 }.sorted { abs($0.amount) > abs($1.amount) }
            .enumerated().map { DayReportItem(id: "cash-\($0.offset)", label: $0.element.label, quantity: 1, amount: $0.element.amount) }
    }
}
