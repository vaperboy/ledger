import Foundation
import GameCore
import Finance
import Businesses

public struct DayAccrualMark: Sendable {
    var profit: [Int: Double] = [:]
    var interest: [Int: Double] = [:]
    var unbooked: [Int: Double] = [:]
    var totals: [Int: [String: Double]] = [:]
    var dayEnds: [Int: [Double]] = [:]
    var monthEnds: [Int: [[String: Double]]] = [:]
    var parts: [Int: [GameState.DayCost]] = [:]
}

public enum DayAccrual {
    static let key = CompanyKey.dayAccrual
    static let daysPerMonth = 30.0
    static let daysKept = 8
    public static let windowDays = 7
    public static let monthDays = 30
    static let pointProfit = "_p"
    static let pointSales = "_s"

    struct Store {
        var week = 0.0
        var interest = 0.0
        var fixed = 0.0
        var gross = 0.0
        var dailyInterest = 0.0
        var lastInterestDay: Int?
        var slotInterest = 0.0
        var days: [Double] = []
        var dayEnds: [Double] = []
        var monthEnds: [[String: Double]] = []
        var parts: [GameState.DayCost] = []

        init(_ v: JSONValue) {
            week = v["w"].double
            interest = v["i"].double
            fixed = v["f"].double
            gross = v["g"].double
            dailyInterest = v["ir"].double
            lastInterestDay = v["il"].isNull ? nil : v["il"].int
            slotInterest = v["si"].double
            days = v["dp"].array.map { $0.double }
            dayEnds = v["pe"].array.map { $0.double }
            monthEnds = v["me"].array.map { (e: JSONValue) -> [String: Double] in e.object.mapValues { $0.double } }
            parts = v["fp"].array.map { GameState.DayCost(book: $0["b"].string, name: $0["n"].string, amount: $0["a"].double) }
        }

        var json: JSONValue {
            var o: [String: JSONValue] = ["w": .number(week), "i": .number(interest), "f": .number(fixed), "g": .number(gross),
                                          "ir": .number(dailyInterest), "si": .number(slotInterest)]
            if let d = lastInterestDay { o["il"] = .number(Double(d)) }
            if !days.isEmpty { o["dp"] = .array(days.map { .number($0) }) }
            if !dayEnds.isEmpty { o["pe"] = .array(dayEnds.map { .number($0) }) }
            if !monthEnds.isEmpty { o["me"] = .array(monthEnds.map { (e: [String: Double]) -> JSONValue in .object(e.mapValues { .number($0) }) }) }
            if !parts.isEmpty { o["fp"] = .array(parts.map { .object(["b": .string($0.book), "n": .string($0.name), "a": .number($0.amount)]) }) }
            return .object(o)
        }

        var unbooked: Double { week - interest }
    }

    static func store(_ co: Company) -> Store { Store(co.value(key)) }

    public static func unbooked(_ co: Company) -> Double { store(co).unbooked }

    public static func dayProfits(_ co: Company) -> [Double] { store(co).days }

    public static func profitToday(_ co: Company) -> Double { store(co).days.last ?? 0 }

    static func profit(_ co: Company) -> Double { PeriodTotals.profit(co.activity.total) }

    static func profitSoFar(_ co: Company) -> Double { profit(co) + unbooked(co) }

    static func profitBeforeWindow(_ co: Company) -> Double {
        let st = store(co)
        if let start = st.dayEnds.first { return start }
        if st.days.isEmpty { return profit(co) - co.activity.estimatedProfit(.week) }
        return profitSoFar(co) - st.days.suffix(windowDays).reduce(0, +)
    }

    static func dayEndsNow(_ co: Company) -> [Double] {
        let st = store(co)
        let now: Double = profitSoFar(co)
        var ends: [Double] = st.dayEnds
        if ends.isEmpty {
            if st.days.isEmpty { return [profitBeforeWindow(co), now] }
            var end: Double = now
            for made in st.days.suffix(windowDays - 1).reversed() {
                end -= made
                ends.insert(end, at: 0)
            }
        }
        return Array((ends + [now]).suffix(windowDays))
    }

    public static func lastSevenDays(_ co: Company) -> Double { profitSoFar(co) - profitBeforeWindow(co) }

    static func point(_ co: Company, week: Int, day: Int) -> [String: Double] {
        let total: [String: Double] = co.activity.total
        let log: JSONValue = co.value(CompanyKey.dayLog)
        let takings: Double = !log["w"].isNull && log["w"].int == GameCalendar.cycle(companyID: co.id, week: week, day: day) ? log["r"].double : 0
        var out: [String: Double] = [:]
        for key in PeriodTotals.expenseCategories where (total[key] ?? 0) != 0 { out[key] = total[key] }
        out[pointProfit] = profitSoFar(co)
        out[pointSales] = (total["rev"] ?? 0) + takings
        return out
    }

    static func monthPoints(_ co: Company, week: Int, day: Int) -> [[String: Double]] {
        store(co).monthEnds + [point(co, week: week, day: day)]
    }

    public static func mark(_ s: GameState) -> DayAccrualMark {
        var m = DayAccrualMark()
        for co in s.companies where co.status.isLive {
            m.profit[co.id] = profit(co)
            m.interest[co.id] = co.activity.total["int"] ?? 0
            m.unbooked[co.id] = unbooked(co)
            m.totals[co.id] = co.activity.total
            m.dayEnds[co.id] = dayEndsNow(co)
            m.monthEnds[co.id] = Array(monthPoints(co, week: s.week, day: s.day).suffix(monthDays))
            m.parts[co.id] = fixedParts(co)
        }
        return m
    }

    static let accrualBooks: [String] = PeriodTotals.expenseCategories.filter { $0 != "cogs" && $0 != "int" }

    static func named(_ totals: [String: Double], from costs: [GameState.DayCost]) -> [GameState.DayCost] {
        var out: [GameState.DayCost] = []
        for book in accrualBooks {
            let total = totals[book] ?? 0
            var left = total
            for c in costs where c.book == book && abs(c.amount) >= 0.005 {
                out.append(c)
                left -= c.amount
            }
            if abs(left) >= 0.5 { out.append(GameState.DayCost(book: book, name: "", amount: left)) }
        }
        return out
    }

    static func costs(_ after: [GameState.DayCost], since before: [GameState.DayCost]) -> [GameState.DayCost] {
        after.compactMap { c in
            let amount = c.amount - (before.first { $0.book == c.book && $0.name == c.name }?.amount ?? 0)
            return abs(amount) < 0.005 ? nil : GameState.DayCost(book: c.book, name: c.name, amount: amount)
        }
    }

    static func fixedParts(_ co: Company) -> [GameState.DayCost] {
        let st = store(co)
        guard st.fixed != 0 else { return [] }
        var parts = st.parts
        if parts.isEmpty {
            for books in [co.activity.week, co.activity.year, co.activity.total] where parts.isEmpty {
                parts = named(books.filter { $0.value > 0 }, from: [])
            }
        }
        let sum = parts.reduce(0) { $0 + $1.amount }
        guard sum != 0 else { return [GameState.DayCost(book: "oth", name: "", amount: st.fixed)] }
        return parts.map { GameState.DayCost(book: $0.book, name: $0.name, amount: $0.amount * st.fixed / sum) }
    }

    static func noteWeek(_ s: inout GameState, companyIndex i: Int, before: [String: Double], named earlier: [GameState.DayCost]) {
        let after: [String: Double] = s.companies[i].activity.total
        func delta(_ k: String) -> Double { (after[k] ?? 0) - (before[k] ?? 0) }
        let cogs: Double = delta("cogs")
        var st = store(s.companies[i])
        st.fixed = PeriodTotals.expenses(after) - PeriodTotals.expenses(before) - cogs - delta("int")
        st.gross = delta("rev") - cogs
        st.slotInterest = delta("int")
        st.week = 0
        var books: [String: Double] = [:]
        for key in accrualBooks { books[key] = delta(key) }
        st.parts = named(books, from: costs(s.transient.dayCosts[s.companies[i].id] ?? [], since: earlier))
        s.companies[i].set(key, st.json)
    }

    static func close(_ s: inout GameState, mark: DayAccrualMark, dailyGross: [Int: Double], data: GameData, context: FinanceContext) -> Double {
        let today: Int = s.week * 7 + s.day
        let homeRate: Double = max(context.homeCurrency(s).rate, 0.000001)
        var total = 0.0
        for i in s.companies.indices where s.companies[i].status.isLive {
            let co = s.companies[i]
            guard let p0 = mark.profit[co.id], let u0 = mark.unbooked[co.id] else { continue }
            var st = store(co)
            st.dayEnds = mark.dayEnds[co.id] ?? st.dayEnds
            st.monthEnds = mark.monthEnds[co.id] ?? st.monthEnds
            let slotToday: Bool = GameCalendar.slot(ofCompany: co.id) == s.day
            let interestBooked: Double = (co.activity.total["int"] ?? 0) - (mark.interest[co.id] ?? 0) - (slotToday ? st.slotInterest : 0)
            if interestBooked > 0.5 {
                if let last = st.lastInterestDay, today > last { st.dailyInterest = interestBooked / Double(today - last) }
                else if st.lastInterestDay == nil { st.dailyInterest = interestBooked / daysPerMonth }
                st.lastInterestDay = today
                st.interest = 0
            }
            if slotToday { st.slotInterest = 0 }
            let daily: Bool = data.catalog[co.type].map { (bd: Trade) -> Bool in DailyTrade.tradesDaily(co, bd) } ?? false
            let gross: Double = daily ? (dailyGross[co.id] ?? 0) : st.gross / 7
            st.week += gross - st.fixed / 7
            st.interest += st.dailyInterest
            let made: Double = profit(s.companies[i]) - p0 + st.unbooked - u0
            st.days = Array((st.days + [jsRound(made)]).suffix(daysKept))
            var facts = s.transient.dayFacts[co.id] ?? GameState.DayCompanyFacts()
            facts.daily = daily
            facts.slotDay = slotToday
            facts.gross = gross
            facts.fixed = st.fixed / 7
            facts.interest = st.dailyInterest
            facts.made = jsRound(made)
            let earlier: [String: Double] = mark.totals[co.id] ?? [:]
            facts.booked = s.companies[i].activity.total.reduce(into: [:]) { (out: inout [String: Double], pair: (key: String, value: Double)) in
                out[pair.key] = pair.value - (earlier[pair.key] ?? 0)
            }
            var after = co
            after.set(key, st.json)
            facts.week = fixedParts(after)
            facts.earlierWeek = mark.parts[co.id] ?? []
            let ran: Bool = co.value("slotRun").int == today
            var outside = facts.booked
            var todays = s.transient.dayCosts[co.id] ?? []
            if ran {
                for part in st.parts { outside[part.book, default: 0] -= part.amount }
                todays = costs(todays, since: st.parts)
            }
            facts.today = named(outside, from: todays)
            facts.slotDay = ran
            s.transient.dayFacts[co.id] = facts
            s.companies[i].set(key, st.json)
            total += jsRound(made) * context.currency(co.countryCode, s).rate / homeRate
        }
        return jsRound(total)
    }
}

public extension GameEngine {
    func companyDayProfits(companyID: Int) -> [Double] {
        state.company(companyID).map { DayAccrual.dayProfits($0) } ?? []
    }
}
