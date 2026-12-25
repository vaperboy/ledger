import Foundation
import GameCore
import Countries
import Employees
import Finance

extension ManagerModel {
    public struct BoardOutlook: Equatable, Sendable {
        public var monthlyGain: Double?
        public var monthsToEarnBack: Int?
        public var toOthers: Double?
        public var yourShare: Double?
    }

    static let smallestPayout = 1_000.0
    static let equipmentWorthAsking = 2_000.0

    public static func payoutAmount(_ s: GameState, _ co: Company, data: GameData) -> Double? {
        guard co.status == .open, !co.value("holders").array.isEmpty, co.ownership < 100 else { return nil }
        let context = FinanceContext(countries: data.countries, trades: data.catalog)
        let half = Payments.payoutRoom(s, co, context) / 2
        let step = World(state: s, data: data).currency(co).scaledPrice(smallestPayout)
        guard step > 0, half >= step else { return nil }
        return (half / step).rounded(.down) * step
    }

    static func payoutDecision(_ s: GameState, _ co: Company, key: String, data: GameData) -> BoardDecision? {
        guard let amount = payoutAmount(s, co, data: data) else { return nil }
        let cur = World(state: s, data: data).currency(co)
        let others = jsRound(amount * (1 - co.ownership / 100))
        let mine = amount - others
        return BoardDecision(id: "payout:\(co.id)", key: key, kind: "payout", companyID: co.id, title: "Pay out \(cur.amount(amount)) from \(co.name)",
                             effect: "The other owners get \(cur.amount(others)) in cash. Your share, \(cur.amount(mine)), stays with you.",
                             cost: others, risk: "The cash is gone from the business.", advisor: advisor(s, co), recommends: false,
                             reason: "It has the profit and the spare cash for it.")
    }

    static func growthDecision(_ s: GameState, _ co: Company, key: String, data: GameData) -> BoardDecision? {
        guard co.status == .open, !co.value("holders").array.isEmpty, co.managerID != nil, let bd = data.catalog[co.type] else { return nil }
        let week = co.lastWeek
        guard week.utilization > 0.9, week.demand > week.capacity * 1.12, let p = bottleneckProposal(s, co, bd, data: data) else { return nil }
        let cur = World(state: s, data: data).currency(co)
        let title: String, effect: String, risk: String, cost: Double
        switch p.kind {
        case "space":
            guard let extra = spaceExtension(s, co, data: data) else { return nil }
            cost = extra.cost
            title = "Extend \(co.name) by \(Int(extra.squareMetres)) m²"
            effect = extra.monthlyRent > 0 ? "A quarter more space. Rent rises by \(cur.amount(extra.monthlyRent)) a month." : "A quarter more space, added to the building you own."
            risk = "If demand falls, the extra space stands empty."
        case "eq":
            guard let item = bd.equipment.first(where: { $0.id == p.id }), p.cost >= cur.scaledPrice(equipmentWorthAsking) else { return nil }
            cost = p.cost
            title = "Buy \(item.name) for \(co.name)"
            effect = "It lifts the limit that holds sales back."
            risk = "If demand falls, it stands idle."
        default:
            return nil
        }
        return BoardDecision(id: "\(p.kind):\(co.id)", key: key, kind: p.kind, companyID: co.id, title: title, effect: effect, cost: cost, risk: risk,
                             advisor: advisor(s, co), recommends: s.cash > cost * 1.5,
                             reason: "We turn customers away: \(p.kind == "space" ? "the room" : "the equipment") is the limit.")
    }

    public static func outlook(_ s: GameState, _ d: BoardDecision, data: GameData) -> BoardOutlook {
        var out = BoardOutlook()
        guard let co = s.company(d.companyID) else { return out }
        let last = co.activityHistory.suffix(3)
        let profit: Double = last.reduce(0) { $0 + $1.profit }
        let revenue: Double = last.reduce(0) { $0 + $1.revenue }
        switch d.kind {
        case "dividend":
            let payout = max(0, profit) * 0.25
            out.toOthers = payout * (1 - co.ownership / 100)
            out.yourShare = payout * co.ownership / 100
        case "payout":
            if let amount = payoutAmount(s, co, data: data) {
                out.toOthers = jsRound(amount * (1 - co.ownership / 100))
                out.yourShare = amount - jsRound(amount * (1 - co.ownership / 100))
            }
        case "close":
            if !last.isEmpty { out.monthlyGain = -profit / Double(last.count) }
        case "space", "eq":
            guard let bd = data.catalog[co.type], revenue > 0 else { return out }
            let week = co.lastWeek
            var units = max(0, week.demand - week.capacity)
            var rent = 0.0
            if d.kind == "space" {
                guard let extra = spaceExtension(s, co, data: data) else { return out }
                units = min(units, week.capacity * 0.25)
                rent = extra.monthlyRent
            }
            let margin = max(0, profit / revenue)
            out.monthlyGain = unmetSales(co, bd, units: units) * 52 / 12 * margin - rent
        default:
            break
        }
        if let gain = out.monthlyGain, gain > 0, d.cost > 0 { out.monthsToEarnBack = max(1, Int(saturating: (d.cost / gain).rounded(.up))) }
        return out
    }

    static func payOut(_ s: inout GameState, companyID: Int, data: GameData, context fc: FinanceContext) -> BoardDecisionResult {
        guard let co = s.company(companyID), let amount = payoutAmount(s, co, data: data) else { return .refused("There is no spare profit to pay out now.") }
        guard Payments.payDividend(&s, companyID: companyID, amount: amount) == .ok else { return .refused("You do not have the cash for that payout.") }
        return .done("\(co.name) paid out \(World(state: s, data: data).currency(co).amount(amount)).")
    }

    static func grow(_ s: inout GameState, _ d: BoardDecision, data: GameData) -> BoardDecisionResult {
        guard let ci = s.companyIndex(d.companyID), let mid = s.companies[ci].managerID, let n = s.people[mid],
              let bd = data.catalog[s.companies[ci].type] else { return .refused("There is nobody to carry it out.") }
        guard s.cash >= d.cost else { return .refused("You do not have the cash for it.") }
        guard let p = bottleneckProposal(s, s.companies[ci], bd, data: data), p.kind == d.kind, buyForProposal(&s, ci, p, n, data: data) else {
            return .refused("It cannot be done now.")
        }
        return .done("\(d.title): done.")
    }
}
