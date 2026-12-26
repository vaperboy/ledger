import Foundation
import GameCore
import Finance
import Businesses

public struct DayAccrualMark: Sendable {
    var profit: [Int: Double] = [:]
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
    static let oneOffs: Set<String> = ["fine", "loss"]
    static let booksDaily = ["rev"] + PeriodTotals.expenseCategories.filter { !oneOffs.contains($0) }

    @TaskLocal static var isOn = true

    static func cents(_ value: Double) -> Double { (value * 100).rounded() / 100 }

    struct Store {
        var weekly: [String: Double] = [:]
        var accrued: [String: Double] = [:]
        var accruedInterest = 0.0
        var dailyInterest = 0.0
        var lastInterestDay: Int?
        var slotInterest = 0.0
        var days: [Double] = []
        var dayEnds: [Double] = []
        var monthEnds: [[String: Double]] = []
        var parts: [GameState.DayCost] = []

        init(_ v: JSONValue) {
            weekly = v["wk"].object.mapValues { $0.double }
            accrued = v["ac"].object.mapValues { $0.double }
            accruedInterest = v["ai"].double
            dailyInterest = v["ir"].double
            lastInterestDay = v["il"].isNull ? nil : v["il"].int
            slotInterest = v["si"].double
            days = v["dp"].array.map { $0.double }
            dayEnds = v["pe"].array.map { $0.double }
            monthEnds = v["me"].array.map { (e: JSONValue) -> [String: Double] in e.object.mapValues { $0.double } }
            parts = v["fp"].array.map { GameState.DayCost(book: $0["b"].string, name: $0["n"].string, amount: $0["a"].double) }
        }

        var json: JSONValue {
            var o: [String: JSONValue] = ["ai": .number(accruedInterest), "ir": .number(dailyInterest), "si": .number(slotInterest)]
            if !weekly.isEmpty { o["wk"] = .object(weekly.mapValues { .number($0) }) }
            if !accrued.isEmpty { o["ac"] = .object(accrued.mapValues { .number($0) }) }
            if let d = lastInterestDay { o["il"] = .number(Double(d)) }
            if !days.isEmpty { o["dp"] = .array(days.map { .number($0) }) }
            if !dayEnds.isEmpty { o["pe"] = .array(dayEnds.map { .number($0) }) }
            if !monthEnds.isEmpty { o["me"] = .array(monthEnds.map { (e: [String: Double]) -> JSONValue in .object(e.mapValues { .number($0) }) }) }
            if !parts.isEmpty { o["fp"] = .array(parts.map { .object(["b": .string($0.book), "n": .string($0.name), "a": .number($0.amount)]) }) }
            return .object(o)
        }
    }

    static func store(_ co: Company) -> Store { Store(co.value(key)) }

    public static func dayProfits(_ co: Company) -> [Double] { store(co).days }

    public static func profitToday(_ co: Company) -> Double { store(co).days.last ?? 0 }

    static func profit(_ co: Company) -> Double { PeriodTotals.profitAfterTax(co.activity.total) }

    static func profitSoFar(_ co: Company) -> Double { profit(co) }

    static func accruedSales(_ co: Company) -> Double { store(co).accrued["rev"] ?? 0 }

    static func profitBeforeWindow(_ co: Company) -> Double {
        let st = store(co)
        if let start = st.dayEnds.first { return start }
        if st.days.isEmpty { return profit(co) - PeriodTotals.profitAfterTax(co.activity.week) }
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
        for key in PeriodTotals.expenseCategories + ["tax"] where (total[key] ?? 0) != 0 { out[key] = total[key] }
        out[pointProfit] = profitSoFar(co)
        out[pointSales] = (total["rev"] ?? 0) + max(0, takings - accruedSales(co))
        return out
    }

    static func monthPoints(_ co: Company, week: Int, day: Int) -> [[String: Double]] {
        store(co).monthEnds + [point(co, week: week, day: day)]
    }

    public static func mark(_ s: GameState) -> DayAccrualMark {
        var m = DayAccrualMark()
        for co in s.companies where co.status.isLive {
            m.profit[co.id] = profit(co)
            var settled: [String: Double] = co.activity.total
            for (category, amount) in overlay(store(co)) { settled[category, default: 0] -= amount }
            m.totals[co.id] = settled
            m.dayEnds[co.id] = dayEndsNow(co)
            m.monthEnds[co.id] = Array(monthPoints(co, week: s.week, day: s.day).suffix(monthDays))
            m.parts[co.id] = weeklyParts(store(co))
        }
        return m
    }

    static func overlay(_ st: Store) -> [String: Double] {
        var out: [String: Double] = st.accrued
        if st.accruedInterest != 0 { out["int", default: 0] += st.accruedInterest }
        return out
    }

    static func overlayProfit(_ st: Store) -> Double { PeriodTotals.profit(overlay(st)) }

    private static func shift(_ s: inout GameState, sign: Double) {
        for i in s.companies.indices {
            let entries = overlay(store(s.companies[i]))
            guard !entries.isEmpty else { continue }
            var act = s.companies[i].activity
            for (category, amount) in entries.sorted(by: { $0.key < $1.key }) {
                act.accrue(category, sign * amount)
                s.books.accrue(category, sign * amount)
            }
            s.companies[i].activity = act
        }
    }

    static func lift(_ s: inout GameState) {
        shift(&s, sign: -1)
        s.transient.accrualLifted = true
    }

    static func apply(_ s: inout GameState) {
        shift(&s, sign: 1)
        s.transient.accrualLifted = false
    }

    static func gone(_ co: Company) -> Bool { !co.status.isLive && !co.isHeldForSale && !co.value(key)["ac"].isNull }

    static func settleGone(_ s: inout GameState) {
        guard !s.transient.accrualLifted else { return }
        for i in s.companies.indices where gone(s.companies[i]) {
            let owed = jsRound(PeriodTotals.profit(store(s.companies[i]).accrued))
            let label = "Last days of \(s.companies[i].name)"
            close(&s, openDaysOf: i)
            if owed > 0 { Payments.playerReceives(&s, owed, label: label) }
            if owed < 0 { Payments.playerPays(&s, -owed, label: label) }
        }
    }

    static func close(_ s: inout GameState, openDaysOf i: Int) {
        var st = store(s.companies[i])
        guard !st.accrued.isEmpty || st.accruedInterest != 0 else { return }
        if st.accruedInterest != 0 {
            var activity = s.companies[i].activity
            activity.accrue("int", -st.accruedInterest)
            s.companies[i].activity = activity
            s.books.accrue("int", -st.accruedInterest)
        }
        st.accrued = [:]
        st.accruedInterest = 0
        s.companies[i].set(key, st.json)
    }

    static func reverse(_ s: inout GameState, companyIndex i: Int) {
        var st = store(s.companies[i])
        guard !st.accrued.isEmpty else { return }
        st.accrued = [:]
        s.companies[i].set(key, st.json)
    }

    static let costBooks: [String] = PeriodTotals.expenseCategories.filter { $0 != "cogs" && $0 != "int" }
    static let weeklyCostBooks: [String] = costBooks.filter { !oneOffs.contains($0) }

    static func named(_ totals: [String: Double], from costs: [GameState.DayCost], books: [String] = costBooks) -> [GameState.DayCost] {
        var out: [GameState.DayCost] = []
        for book in books {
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

    static func weeklyParts(_ st: Store) -> [GameState.DayCost] {
        st.parts.isEmpty ? named(st.weekly, from: [], books: weeklyCostBooks) : st.parts
    }

    static func noteWeek(_ s: inout GameState, companyIndex i: Int, before: [String: Double], named earlier: [GameState.DayCost]) {
        let after: [String: Double] = s.companies[i].activity.total
        func delta(_ k: String) -> Double { Self.cents((after[k] ?? 0) - (before[k] ?? 0)) }
        var st = store(s.companies[i])
        st.weekly = booksDaily.reduce(into: [:]) { (out: inout [String: Double], k: String) in
            if delta(k) != 0 { out[k] = delta(k) }
        }
        st.slotInterest = delta("int")
        st.parts = named(st.weekly, from: costs(s.transient.dayCosts[s.companies[i].id] ?? [], since: earlier), books: weeklyCostBooks)
        s.companies[i].set(key, st.json)
    }

    static func close(_ s: inout GameState, mark: DayAccrualMark, dailyGross: [Int: Double], data: GameData, context: FinanceContext) -> Double {
        let today: Int = s.week * 7 + s.day
        let homeRate: Double = max(context.homeCurrency(s).rate, 0.000001)
        var total = 0.0
        for i in s.companies.indices where s.companies[i].status.isLive {
            let co = s.companies[i]
            guard let p0 = mark.profit[co.id] else { continue }
            var st = store(co)
            st.dayEnds = mark.dayEnds[co.id] ?? st.dayEnds
            st.monthEnds = mark.monthEnds[co.id] ?? st.monthEnds
            let slot: Int = GameCalendar.slot(ofCompany: co.id)
            let slotToday: Bool = slot == s.day
            let earlier: [String: Double] = mark.totals[co.id] ?? [:]
            let interestBooked: Double = (co.activity.total["int"] ?? 0) - (earlier["int"] ?? 0) - (slotToday ? st.slotInterest : 0)
            var shares: [String: Double] = [:]
            var interestShare = 0.0
            if interestBooked > 0.5 {
                if let last = st.lastInterestDay, today > last { st.dailyInterest = interestBooked / Double(today - last) }
                else if st.lastInterestDay == nil { st.dailyInterest = interestBooked / daysPerMonth }
                st.lastInterestDay = today
                st.accruedInterest = 0
            }
            if slotToday { st.slotInterest = 0 }
            let daily: Bool = data.catalog[co.type].map { (bd: Trade) -> Bool in DailyTrade.tradesDaily(co, bd) } ?? false
            if isOn {
                if co.num("slotRun", -100) >= Double(today - 6) {
                    let daysIn = Double((s.day - slot + 7) % 7 + 1)
                    let soldOneByOne = daily || co.type == UsedCarDealer.tradeID
                    for (category, base) in st.weekly where !(soldOneByOne && (category == "rev" || category == "cogs")) {
                        shares[category] = Self.cents(base * daysIn / 7) - (st.accrued[category] ?? 0)
                    }
                }
                if daily {
                    let sold: JSONValue = DailyTrade.soldOn(co, week: s.week, day: s.day)
                    let revenue: Double = Self.cents(sold["r"].double)
                    if revenue != 0 {
                        shares["rev"] = revenue
                        shares["cogs"] = Self.cents(revenue - (dailyGross[co.id] ?? revenue))
                    }
                }
                for (category, share) in shares { st.accrued[category, default: 0] += share }
                interestShare = cents(st.dailyInterest)
                st.accruedInterest += interestShare
            }
            let made: Double = profit(s.companies[i]) + overlayProfit(st) - p0
            st.days = Array((st.days + [jsRound(made)]).suffix(daysKept))
            var facts = s.transient.dayFacts[co.id] ?? GameState.DayCompanyFacts()
            facts.daily = daily
            facts.gross = (shares["rev"] ?? 0) - (shares["cogs"] ?? 0)
            facts.fixed = shares.reduce(0) { $0 + (["rev", "cogs", "int"].contains($1.key) ? 0 : $1.value) }
            facts.interest = interestShare + (shares["int"] ?? 0)
            facts.made = jsRound(made)
            let booked: [String: Double] = s.companies[i].activity.total.reduce(into: [:]) { (out: inout [String: Double], pair: (key: String, value: Double)) in
                out[pair.key] = pair.value - (earlier[pair.key] ?? 0)
            }
            facts.booked = booked
            facts.week = weeklyParts(st)
            facts.earlierWeek = mark.parts[co.id] ?? []
            let ran: Bool = co.value("slotRun").int == today
            var outside = booked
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
