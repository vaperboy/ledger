import Foundation
import GameCore
import Countries
import Employees
import Finance

public struct DayOutlook: Equatable, Sendable {
    public var daysAhead: Int
    public var arrivals: Double
    public var carried: Double
    public var shelf: Double?
    public var stockFactor: Double
    public var price: Double
    public var unitCost: Double
    public var goods: Bool
    var weeklyCapacity: Double?
    var carry: Double
    var used: Double
    var cumulative: Double
    var tradingDays: Double
    var demand: Double = 0
    public var printFloor: Double = 0
    public var minStake: Double = 0

    public var typical: Double { demand / max(1, tradingDays) }

    public var expectedRevenue: Double { (arrivals + carried) * price }

    public var room: Double? { room(factor: 1) }

    public func room(factor f: Double) -> Double? {
        guard let cap = weeklyCapacity else { return nil }
        let more: Double = cumulative + (cap * f + carry) / tradingDays
        return max(0, (min(cap * f + carry - used, more) + 1e-9).rounded(.down))
    }
}

public extension DailyTrade {
    static let printRun: Double = 100
    static let smallestStake: Double = 50

    static func outlook(_ s: GameState, _ co: Company, _ bd: Trade, data: GameData, fromToday: Bool) -> DayOutlook? {
        guard tradesDaily(co, bd) else { return nil }
        let u = setup(s, co, bd, data: data)
        let cap: Double = u.capacity.capacity
        guard cap > 0 else { return nil }
        let sh = shape(bd)
        let goods: Bool = kind(bd) == .goods
        let tradingDays: Double = max(1, Double(sh.filter { (x: Double) -> Bool in x > 0 }.count))
        let wpu: Double = co.lastWages / max(1, cap)
        let overtimeOK: Bool = kind(bd) == .service && wpu > 0 && u.price * (1 - bd.costOfSales) > 1.5 * wpu
        let stretch: Double = overtimeOK ? 1.2 : goods ? 1.1 : 1
        for ahead in 0..<7 {
            let total: Int = s.week * 7 + s.day + ahead + (fromToday ? 0 : 1)
            let week: Int = total / 7
            let day: Int = total % 7
            let cycle: Int = GameCalendar.cycle(companyID: co.id, week: week, day: day)
            let wd: Int = weekday(week: cycle, day: day)
            guard sh[wd] > 0 else { continue }
            let dl: JSONValue = co.value(CompanyKey.dayLog)
            let log: Log = (!dl["w"].isNull && dl["w"].int == cycle) ? Log(json: dl) : newLog(for: co, week: cycle)
            let weather = week == s.week ? u.weather[day] : Weather.dayMultipliers(for: co, trade: bd, week: week, seed: s.seed, shares: weekShares(bd, week: week), tables: data.balance.weather)[day]
            let money: Currency = World(state: s, data: data).currency(co)
            return DayOutlook(daysAhead: ahead, arrivals: u.demand.customers * sh[wd] * weather, carried: log.queue * keepShare(bd, sh),
                              shelf: goods ? Shelf.openingStock(co, bd, weekday: wd, demand: u.demand.customers) : nil,
                              stockFactor: u.stockFactor, price: u.price, unitCost: u.unitCost, goods: goods,
                              weeklyCapacity: goods && !servedFamilies.contains(bd.family) ? nil : cap * stretch, carry: log.carry, used: log.units,
                              cumulative: log.cumulativeRoom ?? 0, tradingDays: tradingDays, demand: u.demand.customers,
                              printFloor: money.scaledPrice(printRun), minStake: money.scaledPrice(smallestStake))
        }
        return nil
    }
}
