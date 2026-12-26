import Foundation
import GameCore
import Businesses

public extension GameEngine {
    func unbookedTakings(_ co: Company) -> Double { max(0, takingsSinceWeeklyRun(co) - DayAccrual.accruedSales(co)) }

    internal func takingsSinceWeeklyRun(_ co: Company) -> Double {
        guard let bd = data.catalog[co.type], DailyTrade.tradesDaily(co, bd) else { return 0 }
        let log = co.value(CompanyKey.dayLog)
        guard !log["w"].isNull, log["w"].int == GameCalendar.cycle(companyID: co.id, week: state.week, day: state.day) else { return 0 }
        return log["r"].double
    }

    internal func bookedSalesBeforeWindow(_ co: Company) -> Double {
        let log = co.value(CompanyKey.lastDayLog)
        let cycle = GameCalendar.cycle(companyID: co.id, week: state.week, day: state.day)
        guard !log["w"].isNull, log["w"].int == cycle - 1 else { return 0 }
        let firstDay = state.week * 7 + state.day - DayAccrual.windowDays + 1
        return (0..<DayAccrual.windowDays).reduce(0) { (sum: Double, day: Int) -> Double in
            let week = cycle - 1 + (day < GameCalendar.slot(ofCompany: co.id) ? 1 : 0)
            return week * 7 + day < firstDay ? sum + log["days"][String(day)]["r"].double : sum
        }
    }
}
