import Foundation
import GameCore

public enum OwnerAttention {
    public static let lastActionKey = "lastAct"
    public static let graceWeeks = 1
    public static let weeklyLoss = 0.5
    public static let managerCoversFromQuality = 0.6
    public static let floorFactor = 0.05

    public static func stamp(_ s: inout GameState, companyID: Int) {
        guard let i = s.companyIndex(companyID) else { return }
        s.companies[i].set(lastActionKey, .number(Double(s.week)))
    }

    public static func idleWeeks(_ co: Company, week: Int) -> Int {
        let since = co.value(lastActionKey).isNull ? (co.openedWeek ?? co.foundedWeek) : Int(co.num(lastActionKey))
        return max(0, week - since)
    }

    public static func weeklyLossRate(_ co: Company, _ bd: Trade, people: [Int: Person]) -> Double {
        guard co.managerID != nil else { return weeklyLoss }
        let q = ManagerModel.quality(co, bd, people: people)
        return weeklyLoss * clamp((managerCoversFromQuality - q) / managerCoversFromQuality, 0, 1)
    }

    public static func factor(_ co: Company, _ bd: Trade, _ w: World) -> Double {
        let rate = weeklyLossRate(co, bd, people: w.state.people)
        let idle = idleWeeks(co, week: w.state.week) - graceWeeks
        guard rate > 0, idle > 0 else { return 1 }
        return max(floorFactor, pow(1 - rate, Double(idle)))
    }
}
