import Foundation
import GameCore
import Businesses

public extension GameEngine {
    func unbookedTakings(_ co: Company) -> Double {
        guard let bd = data.catalog[co.type], DailyTrade.tradesDaily(co, bd) else { return 0 }
        let log = co.value(CompanyKey.dayLog)
        guard !log["w"].isNull, log["w"].int == GameCalendar.cycle(companyID: co.id, week: state.week, day: state.day) else { return 0 }
        return log["r"].double
    }
}
