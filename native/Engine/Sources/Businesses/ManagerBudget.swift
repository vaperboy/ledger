import Foundation
import GameCore
import Countries
import Employees
import Finance

public enum ManagerPower: String, CaseIterable, Sendable {
    case hire, equipment, prices, suppliers, dismiss

    public struct Rule: Equatable, Sendable {
        public var allowed: Bool
        public var text: String
    }

    public var title: String {
        switch self {
        case .hire: return "Hire to fill gaps"
        case .equipment: return "Buy equipment"
        case .prices: return "Change prices"
        case .suppliers: return "Sign suppliers"
        case .dismiss: return "Let staff go"
        }
    }

    public func rule(_ a: Authority) -> Rule {
        let asks = Rule(allowed: false, text: "Asks you")
        switch (self, a) {
        case (.dismiss, _), (.suppliers, .asksFirst), (.suppliers, .withinBudget), (_, .asksFirst): return asks
        case (.prices, .withinBudget): return Rule(allowed: true, text: "Up to \(Figures.percent(ManagerModel.priceLimit, decimals: 0))")
        case (.hire, .withinBudget), (.equipment, .withinBudget): return Rule(allowed: true, text: "Within budget")
        default: return Rule(allowed: true, text: "Yes")
        }
    }
}

public enum SpendGate: Equatable, Sendable {
    case go
    case ask
    case hold
}

public struct ManagerAction: Equatable, Identifiable, Sendable {
    public var id: Int
    public var week: Int
    public var kind: String
    public var title: String
    public var amount: Double
    public var reason: String
    public var digested: Bool
    public var weekly: Double = 0
    public var weeklyGain: Double?
    public var verdict: ManagerVerdict?
    public var teachable: Bool { ManagerModel.teachableKinds.contains(kind) }
    public var spendsBudget: Bool { ManagerModel.budgetKinds.contains(kind) }
}

public enum ManagerVerdict: Int, Equatable, Sendable {
    case goodCall = 1, askNextTime = 2
}

extension ManagerModel {
    public static let teachableKinds: Set<String> = ["hire", "equipment", "service", "price", "ads"]
    static let askRulesKey = "mgrMust"
    public static let priceLimit = 0.10
    public static let guardWeeks = 4.0
    static let budgetKinds: Set<String> = ["hire", "equipment", "service"]
    static let keptActions = 40
    static let askQuietWeeks = 4
    public static let actionsKey = "mgrActs"

    public static func recentMonthlyRevenue(_ co: Company) -> Double {
        let h = co.activityHistory.suffix(3)
        return h.isEmpty ? 0 : h.reduce(0) { $0 + $1.revenue } / Double(h.count)
    }

    public static func defaultWeeklyBudget(_ co: Company, _ s: GameState, data: GameData) -> Double {
        let cur = World(state: s, data: data).currency(co)
        return cur.roundedStep(max(weekCost(s, co, data: data), cur.scaledPrice(500)), about: 100)
    }

    public static func weeklyBudget(of co: Company, _ s: GameState, data: GameData) -> Double {
        let set = co.value(CompanyKey.authority)["wb"]
        return set.isNull ? defaultWeeklyBudget(co, s, data: data) : max(0, set.double)
    }

    public static func budgetStep(_ co: Company, _ s: GameState, data: GameData) -> Double {
        let cur = World(state: s, data: data).currency(co)
        return max(cur.scaledPrice(50), cur.roundedStep(defaultWeeklyBudget(co, s, data: data) * 0.1, about: 100))
    }

    public static func setWeeklyBudget(_ s: inout GameState, companyID: Int, amount: Double, data: GameData) {
        guard let ci = s.companyIndex(companyID) else { return }
        var rec = s.companies[ci].value(CompanyKey.authority)
        var o = rec.isNull ? [:] : rec.object
        o["wb"] = .number(max(0, amount))
        rec = .object(o)
        s.companies[ci].set(CompanyKey.authority, rec)
    }

    public static func serviceLimit(of co: Company) -> Double {
        max(0, co.value(CompanyKey.authority)["svc"].double)
    }

    public static func setServiceLimit(_ s: inout GameState, companyID: Int, amount: Double) {
        guard let ci = s.companyIndex(companyID) else { return }
        let rec = s.companies[ci].value(CompanyKey.authority)
        var o = rec.isNull ? Authority.initialAuth.object : rec.object
        o["svc"] = .number(max(0, amount))
        s.companies[ci].set(CompanyKey.authority, .object(o))
    }

    public static func acceptsService(_ co: Company, price: Double) -> Bool {
        co.managerID != nil && price > 0 && price <= serviceLimit(of: co)
    }

    public static func actions(_ co: Company) -> [ManagerAction] {
        co.value(actionsKey).array.enumerated().map { i, j in
            ManagerAction(id: i, week: j["w"].int, kind: j["k"].string, title: j["t"].string, amount: j["a"].double, reason: j["r"].string, digested: j["d"].bool, weekly: j["s"].double, weeklyGain: j["v"].isNull ? nil : j["v"].double, verdict: ManagerVerdict(rawValue: j["g"].int))
        }
    }

    public static func asksFirst(_ co: Company, kind: String) -> Bool {
        co.value(askRulesKey).array.contains { $0.string == kind }
    }

    public static func judge(_ s: inout GameState, companyID: Int, actionID: Int, verdict: ManagerVerdict) -> Bool {
        guard let ci = s.companyIndex(companyID) else { return false }
        var log = s.companies[ci].value(actionsKey).array
        guard log.indices.contains(actionID) else { return false }
        let kind: String = log[actionID]["k"].string
        guard teachableKinds.contains(kind) else { return false }
        var entry = log[actionID].object
        entry["g"] = .number(Double(verdict.rawValue))
        log[actionID] = .object(entry)
        s.companies[ci].set(actionsKey, .array(log))
        var rules: [String] = s.companies[ci].value(askRulesKey).array.map { $0.string }.filter { $0 != kind }
        if verdict == .askNextTime { rules.append(kind) }
        s.companies[ci].set(askRulesKey, .array(rules.map { .string($0) }))
        return true
    }

    public static func spentThisWeek(_ co: Company, week: Int) -> Double {
        actions(co).filter { $0.week == week && $0.spendsBudget }.reduce(0) { $0 + $1.amount }
    }

    public static func budgetLeft(of co: Company, _ s: GameState, data: GameData) -> Double {
        max(0, weeklyBudget(of: co, s, data: data) - spentThisWeek(co, week: s.week))
    }

    public static func gate(_ s: GameState, _ co: Company, power: ManagerPower, amount: Double = 0, priceChange: Double = 0, authority given: Authority? = nil, data: GameData) -> SpendGate {
        let a = given ?? authority(of: co)
        switch power {
        case .dismiss: return .ask
        case .suppliers: return a == .fullTrust ? .go : .ask
        case .prices:
            if asksFirst(co, kind: "price") { return .ask }
            switch a {
            case .asksFirst: return .ask
            case .withinBudget: return priceChange <= priceLimit + 1e-9 ? .go : .ask
            case .fullTrust: return .go
            }
        case .hire, .equipment:
            if a == .asksFirst || asksFirst(co, kind: power == .hire ? "hire" : "equipment") { return .ask }
            if a == .withinBudget && amount > budgetLeft(of: co, s, data: data) + 1e-9 { return .ask }
            return s.cash - amount - max(0, TaxBills.owed(s) - TaxBills.billDue(s)) >= GoodsFlow.committedCash(s, data: data, weeks: guardWeeks) ? .go : .hold
        }
    }

    public static func withinBudget(_ co: Company, amount: Double, _ s: GameState, data: GameData) -> Bool {
        guard co.managerID != nil else { return false }
        switch authority(of: co) {
        case .asksFirst: return false
        case .withinBudget: return amount <= weeklyBudget(of: co, s, data: data)
        case .fullTrust: return true
        }
    }

    public static func payLimit(of co: Company, _ s: GameState, data: GameData) -> Double {
        switch authority(of: co) {
        case .asksFirst: return 0
        case .withinBudget: return weeklyBudget(of: co, s, data: data)
        case .fullTrust: return 1e12
        }
    }

    public static func demandReason(_ co: Company) -> String {
        let lw = co.lastWeek
        guard co.hasLastWeek, lw.capacity > 0, lw.demand > lw.capacity else { return "to keep up with the customers we expect" }
        let turned = Int(saturating: jsRound(lw.demand - lw.capacity))
        return "\(turned) \(turned == 1 ? "customer was" : "customers were") turned away last week"
    }

    static func recordAction(_ s: inout GameState, companyIndex ci: Int, kind: String, title: String, amount: Double = 0, weekly: Double = 0, reason: String, gain: Double? = nil) {
        var log = s.companies[ci].value(actionsKey).array
        var entry: [String: JSONValue] = ["w": .number(Double(s.week)), "k": .string(kind), "t": .string(title), "a": .number(amount), "r": .string(reason)]
        if weekly != 0 { entry["s"] = .number(weekly) }
        if let gain { entry["v"] = .number(jsRound(gain)) }
        log.append(.object(entry))
        s.companies[ci].set(actionsKey, .array(Array(log.suffix(keptActions))))
    }

    static func askQuiet(_ co: Company, key: String, week: Int) -> Bool {
        let last = co.value(CompanyKey.flags)["mgrAsk"][key]
        return !last.isNull && week - last.int < askQuietWeeks
    }

    static func askOwner(_ s: inout GameState, companyIndex ci: Int, kind: String, role: String = "", id: String = "", qty: Int = 1, staffID: Int = 0, cost: Double, title: String, reason: String, data: GameData) {
        let co = s.companies[ci]
        guard let mid = co.managerID, let n = s.people[mid] else { return }
        let key = kind + role + id
        if askQuiet(co, key: key, week: s.week) { return }
        if s.messages.contains(where: { $0.companyID == co.id && $0.status == "open" && $0.actionID == "prop" && $0.value("data")["k"].string == key }) { return }
        var fl = co.value(CompanyKey.flags)
        var asked = fl["mgrAsk"]
        if asked.isNull { asked = .object([:]) }
        asked[key] = .number(Double(s.week))
        fl["mgrAsk"] = asked
        s.companies[ci].set(CompanyKey.flags, fl)
        let cur = World(state: s, data: data).currency(co)
        let price = cost > 0 ? " About \(cur.amount(cost))." : ""
        s.postEvent(kind: "ask", from: n.name, title: title, body: reason.prefix(1).uppercased() + reason.dropFirst() + "." + price, companyID: co.id, tone: "n", status: "open",
                     options: [.option("Approve", cost > 0 ? "About \(cur.amount(cost))" : ""), .option("Not now")], action: "prop",
                     data: .object(["t": .string(kind), "k": .string(key), "role": .string(role), "id": .string(id), "qty": .number(Double(qty)), "sid": .number(Double(staffID)), "cost": .number(cost), "gate": .number(1)]),
                     expiresWeek: s.week + 3, event: "manager.ask", severity: .normal,
                     ignore: IgnoreOutcome(.choice(1), line: "\(n.name) left it, as you gave no answer."))
    }

    static let spendingAsks: Set<String> = ["eq", "veh", "space", "fill"]

    public static func weeklyLimit(toAllow messageID: Int, _ s: GameState, companyID: Int, data: GameData) -> Double? {
        guard let co = s.company(companyID), co.managerID != nil, authority(of: co) != .fullTrust,
              let m = s.messages.first(where: { $0.id == messageID }), m.companyID == companyID, m.status == "open", m.actionID == "prop",
              spendingAsks.contains(m.value("data")["t"].string) else { return nil }
        let cost = m.value("data")["cost"].double
        guard cost > 0 else { return nil }
        let step = budgetStep(co, s, data: data)
        return max(weeklyBudget(of: co, s, data: data), (cost / step).rounded(.up) * step)
    }

    public static func allow(_ s: inout GameState, companyID: Int, weekly: Double, data: GameData) {
        guard let co = s.company(companyID), co.managerID != nil else { return }
        setAuthority(&s, companyID: companyID, authority: max(authority(of: co), .withinBudget))
        setWeeklyBudget(&s, companyID: companyID, amount: weekly, data: data)
    }

    public struct Ask: Equatable, Identifiable, Sendable {
        public var id: Int
        public var title: String
        public var reason: String
        public var cost: Double
    }

    public static func pendingAsks(_ s: GameState, companyID: Int) -> [Ask] {
        s.messages.filter { $0.companyID == companyID && $0.status == "open" && $0.actionID == "prop" }
            .map { Ask(id: $0.id, title: $0.title, reason: $0.body, cost: $0.value("data")["cost"].double) }
    }
}
