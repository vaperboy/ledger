import Foundation
import GameCore
import Countries

public struct ManagerHelp: Equatable, Identifiable, Sendable {
    public enum Kind: String, Sendable { case budget, time, target }
    public var kind: Kind
    public var title: String
    public var detail: String
    public var done: String
    public var id: String { kind.rawValue }
}

extension ManagerModel {
    public static let timeKey = "mgrTime"
    public static let timeWeeks = 4
    public static let timeMood = 4.0

    public static func timeUntil(_ co: Company, week: Int) -> Int? {
        let record = co.value(timeKey)
        guard !record.isNull, record["m"].int == co.managerID, record["u"].int >= week else { return nil }
        return record["u"].int
    }

    static func moreBudget(_ co: Company, _ s: GameState, data: GameData) -> Double? {
        switch authority(of: co) {
        case .fullTrust: return nil
        case .asksFirst: return weeklyBudget(of: co, s, data: data)
        case .withinBudget: return weeklyBudget(of: co, s, data: data) + budgetStep(co, s, data: data)
        }
    }

    static func easierProfit(_ co: Company, _ s: GameState, data: GameData, weekProfit: Double? = nil) -> Double? {
        let now = weekProfit ?? weeklyProfit(co), goal = profitTarget(of: co, s, data: data)
        guard now < goal else { return nil }
        let half = World(state: s, data: data).currency(co).roundedStep((now + goal) / 2, about: 100)
        return half < goal && half > now ? half : nil
    }

    static func easierRating(_ co: Company) -> Double? {
        guard ManagerTargets.hasRating(co) else { return nil }
        let now = Reviews.rating(co), goal = ratingTarget(of: co)
        let next = jsRound((floor(now * 10 + 1e-6) / 10 + ratingStep) * 10) / 10
        return now < goal && next < goal - 1e-9 && next >= 1 ? next : nil
    }

    static func help(_ s: GameState, _ co: Company, name: String, data: GameData, weekProfit: Double? = nil) -> [ManagerHelp] {
        let cur = World(state: s, data: data).currency(co)
        var out: [ManagerHelp] = []
        if let budget = moreBudget(co, s, data: data) {
            let asks = authority(of: co) == .asksFirst
            out.append(ManagerHelp(kind: .budget, title: asks ? "Let \(name) spend without asking" : "Give \(name) more money to work with",
                                   detail: "Up to \(cur.amount(budget)) a week on hiring and equipment, without asking you. It is spent only if something is needed.",
                                   done: "\(name) may spend up to \(cur.amount(budget)) a week."))
        }
        if timeUntil(co, week: s.week) == nil {
            out.append(ManagerHelp(kind: .time, title: "Give \(name) more time",
                                   detail: "The next month end will not count against \(name), and \(name) likes the job a bit more. The company earns the same.",
                                   done: "\(name) has more time."))
        }
        if let profit = easierProfit(co, s, data: data, weekProfit: weekProfit) {
            let goal = profit < 0 ? "lose no more than \(cur.amount(-profit)) a week" : "make \(cur.amount(profit)) a week"
            out.append(ManagerHelp(kind: .target, title: "Set a target \(name) can reach",
                                   detail: "New target: \(goal). It is half way from today.",
                                   done: "New target: \(goal)."))
        } else if let rating = easierRating(co) {
            let shown = String(format: "%.1f", rating)
            out.append(ManagerHelp(kind: .target, title: "Set a target \(name) can reach",
                                   detail: "New target: a customer rating of \(shown). It is one step up from today.",
                                   done: "New target: rating \(shown)."))
        }
        return out
    }

    public static func giveHelp(_ s: inout GameState, companyID: Int, kind: ManagerHelp.Kind, data: GameData, weekProfit: Double? = nil) -> Bool {
        guard let ci = s.companyIndex(companyID), let managerID = s.companies[ci].managerID else { return false }
        let co = s.companies[ci]
        switch kind {
        case .budget:
            guard let budget = moreBudget(co, s, data: data) else { return false }
            allow(&s, companyID: companyID, weekly: budget, data: data)
        case .time:
            guard timeUntil(co, week: s.week) == nil else { return false }
            var until = s.week + timeWeeks
            while !GameCalendar.isMonthEnd(week: until) { until += 1 }
            s.companies[ci].set(timeKey, .object(["u": .number(Double(until)), "m": .number(Double(managerID))]))
            s.companies[ci].set(CompanyKey.mood, clamp(mood(co) + timeMood, 0, 100))
        case .target:
            if let profit = easierProfit(co, s, data: data, weekProfit: weekProfit) {
                setProfitTarget(&s, companyID: companyID, amount: profit)
            } else if let rating = easierRating(co) {
                setRatingTarget(&s, companyID: companyID, rating: rating)
            } else {
                return false
            }
        }
        return true
    }
}
