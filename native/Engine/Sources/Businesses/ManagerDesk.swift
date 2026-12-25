import Foundation
import GameCore
import Countries
import Employees
import Finance

public struct ManagerDesk: Equatable, Sendable {
    public struct Power: Equatable, Identifiable, Sendable {
        public var id: String
        public var title: String
        public var text: String
        public var allowed: Bool
    }

    public struct Target: Equatable, Identifiable, Sendable {
        public var id: String
        public var title: String
        public var target: Double
        public var now: Double
        public var known: Bool
        public var onTrack: Bool
    }

    public var skill: Double
    public var mood: Double
    public var authority: Authority
    public var direction: ManagerModel.Direction?
    public var directionLine: String
    public var powers: [Power]
    public var weeklyBudget: Double
    public var spent: Double
    public var left: Double
    public var budgetStep: Double
    public var targets: [Target]
    public var budgetOnTrack: Bool
    public var onTrack: Bool
    public var managerLine: String
    public var actions: [ManagerAction]
    public var asks: [ManagerModel.Ask]
    public var help: [ManagerHelp]
    public var timeUntilWeek: Int?
}

extension ManagerModel {
    static let targetsKey = "mgrTg"
    static let defaultRatingTarget = 4.0
    static let ratingStep = 0.1
    static let shownActions = 8

    public static func directionLine(_ d: Direction?) -> String {
        d?.text ?? Direction.describe(steps: 0, share: Direction.steadyMarketingShare)
    }

    public static func weeklyProfit(_ co: Company) -> Double {
        guard let last = co.activityHistory.last(where: { $0.revenue > 0 }) else { return co.activity.estimatedProfit(.week) }
        return last.profit / 4.33
    }

    public static func profitTarget(of co: Company, _ s: GameState, data: GameData) -> Double {
        let set = co.value(targetsKey)["p"]
        if !set.isNull { return set.double }
        let cur = World(state: s, data: data).currency(co)
        let recent = co.activityHistory.suffix(3).filter { $0.revenue > 0 }
        guard !recent.isEmpty else { return cur.scaledPrice(200) }
        let average = recent.reduce(0) { $0 + $1.profit } / Double(recent.count) / 4.33
        return cur.roundedStep(average < 0 ? average / 2 : average, about: 100)
    }

    static let fittedRatingRise = 0.3

    static func fitTargets(_ s: inout GameState, _ ci: Int) {
        var t = s.companies[ci].value(targetsKey)
        if !t.isNull { t["p"] = .null; t["r"] = .null }
        let co = s.companies[ci]
        if ManagerTargets.hasRating(co), Reviews.rating(co) + fittedRatingRise < defaultRatingTarget {
            if t.isNull { t = .object([:]) }
            t["r"] = .number(jsRound(clamp(floor(Reviews.rating(co) * 10 + 1e-6) / 10 + fittedRatingRise, 1, 5) * 10) / 10)
        }
        if !t.isNull { s.companies[ci].set(targetsKey, t) }
    }

    public static func ratingTarget(of co: Company) -> Double {
        let set = co.value(targetsKey)["r"]
        return set.isNull ? defaultRatingTarget : set.double
    }

    public static func profitStep(_ co: Company, _ s: GameState, data: GameData) -> Double {
        let cur = World(state: s, data: data).currency(co)
        return max(cur.scaledPrice(50), cur.roundedStep(defaultWeeklyBudget(co, s, data: data) * 0.1, about: 100))
    }

    public static func setProfitTarget(_ s: inout GameState, companyID: Int, amount: Double) {
        guard let ci = s.companyIndex(companyID) else { return }
        var t = s.companies[ci].value(targetsKey)
        if t.isNull { t = .object([:]) }
        t["p"] = .number(amount)
        s.companies[ci].set(targetsKey, t)
    }

    public static func setRatingTarget(_ s: inout GameState, companyID: Int, rating: Double) {
        guard let ci = s.companyIndex(companyID) else { return }
        var t = s.companies[ci].value(targetsKey)
        if t.isNull { t = .object([:]) }
        t["r"] = .number(clamp(jsRound(rating * 10) / 10, 1, 5))
        s.companies[ci].set(targetsKey, t)
    }

    static func deskTargets(_ co: Company, _ s: GameState, data: GameData, weekProfit: Double? = nil) -> [ManagerDesk.Target] {
        let rows = StaffingPlan.plan(s, companyID: co.id, data: data).filter { !$0.seasonal && $0.role != StaffingPlan.managerRole }
        let teamTarget = Double(rows.reduce(0) { $0 + $1.target }), teamNow = Double(rows.reduce(0) { $0 + $1.filled })
        let profitGoal = profitTarget(of: co, s, data: data), profitNow = weekProfit ?? weeklyProfit(co)
        let hasRating = ManagerTargets.hasRating(co)
        let ratingGoal = ratingTarget(of: co), ratingNow = hasRating ? Reviews.rating(co) : 0
        return [
            ManagerDesk.Target(id: "profit", title: "Profit", target: profitGoal, now: profitNow, known: true, onTrack: profitNow >= profitGoal),
            ManagerDesk.Target(id: "team", title: "Team size", target: teamTarget, now: teamNow, known: true, onTrack: teamNow >= teamTarget),
            ManagerDesk.Target(id: "rating", title: "Customer rating", target: ratingGoal, now: ratingNow, known: hasRating, onTrack: !hasRating || ratingNow >= ratingGoal),
        ]
    }

    public static func desk(_ s: GameState, companyID: Int, data: GameData, weekProfit: Double? = nil) -> ManagerDesk? {
        guard let co = s.company(companyID), co.managerID != nil else { return nil }
        let a = authority(of: co)
        let budget = weeklyBudget(of: co, s, data: data)
        let spent = spentThisWeek(co, week: s.week)
        let targets = deskTargets(co, s, data: data, weekProfit: weekProfit)
        let budgetOnTrack = spent <= budget + 1e-9
        let direction = direction(of: co)
        let onTrack = budgetOnTrack && targets.allSatisfy { $0.onTrack }
        let name = co.managerID.flatMap { s.people[$0]?.name.split(separator: " ").first.map(String.init) } ?? "The manager"
        return ManagerDesk(
            skill: (data.catalog[co.type].map { quality(co, $0, people: s.people) } ?? 0) * 100, mood: mood(co),
            authority: a, direction: direction, directionLine: directionLine(direction),
            powers: ManagerPower.allCases.map { p in let r = p.rule(a); return ManagerDesk.Power(id: p.rawValue, title: p.title, text: r.text, allowed: r.allowed) },
            weeklyBudget: budget, spent: spent, left: max(0, budget - spent), budgetStep: budgetStep(co, s, data: data),
            targets: targets, budgetOnTrack: budgetOnTrack, onTrack: onTrack,
            managerLine: ManagerVoice.scorecard(s, companyID: companyID, data: data, weekProfit: weekProfit)?.verdict ?? "",
            actions: Array(actions(co).reversed().prefix(shownActions)), asks: pendingAsks(s, companyID: companyID),
            help: onTrack ? [] : help(s, co, name: name, data: data, weekProfit: weekProfit), timeUntilWeek: timeUntil(co, week: s.week))
    }
}
