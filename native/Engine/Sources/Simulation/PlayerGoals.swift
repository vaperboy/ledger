import Foundation
import GameCore
import Countries
import Finance
import Businesses

public enum PlayerGoals {

    static func live(_ s: GameState) -> [Company] { s.companies.filter { $0.status == .open } }
    static func openComplaints(_ s: GameState) -> Int { live(s).reduce(0) { $0 + Satisfaction.openComplaints($1).count } }

    static func stepsLive(_ s: GameState) -> [Company] { s.companies.filter { $0.status.isLive } }

    public static func stepDone(_ id: String, _ s: GameState) -> Bool {
        let L = stepsLive(s)
        switch id {
        case "co": return !L.isEmpty
        case "staff": return L.contains { !s.staff(of: $0).isEmpty }
        case "open": return L.contains { $0.status == .open }
        case "week": return !((s.rest[StateKey.reports]?[ReportKind.week.storeKey] ?? .null).array.isEmpty)
        case "sell": return L.contains { $0.value("chose").int != 0 || SalesItems.hasOwnPrices($0) }
        case "ad": return L.contains { $0.value("mkt").object.values.contains { $0["b"].double > 0 } }
        case "inbox": return s.messages.contains { !$0.options.isEmpty && $0.value("pick").int >= 0 && !$0.value("pick").isNull && !$0.flag("auto") && $0.value("mgrName").isNull }
        case "profit": return L.contains { $0.activityHistory.contains { $0.profit > 0 } }
        case "mgr": return L.contains { $0.managerID != nil || !$0.value("asst").isNull }
        default: return false
        }
    }

    public struct LadderGoal: Equatable, Sendable {
        public var id: String, title: String, body: String
        public var button: String, link: String
        public var pastTense: String
        public var reward: String
        public var done: Bool
        public var unclaimed: Bool = false
    }

    public static let quietWeeksForM10 = 12

    static let ladderList: [(id: String, title: String, body: String, button: String, link: String, past: String, reward: String)] = [
        ("M1", "Get through your first week", "Tap Next day. Each day trades, each week ends with a report.", "", "", "You got through your first week.", "Your credit score goes up a little"),
        ("M2", "Set your prices", "Move a price up or down and see who still buys.", "Open sales", "sales", "You set your prices.", "More people know the name"),
        ("M3", "Hire your first worker", "Check what they claim before you hire.", "Find workers", "hire", "You hired your first worker.", "A better name as an employer"),
        ("M4", "Answer a decision", "One decision waits on Home each day. Pick a move.", "", "", "You answered your first decision.", "A little better reputation"),
        ("M5", "Word gets around", "Even a small campaign brings people in.", "Open marketing", "marketing", "Your first campaign ran.", ""),
        ("M7", "Make a profit in a month", "Keep the costs in check and the customers coming.", "Open company", "company", "Your first profitable month.", "Your credit score goes up, and you can choose an ambition"),
        ("M8", "Hire a manager", "They run it day to day while you grow.", "Open management", "management", "You hired a manager.", "A better reputation"),
        ("M9", "Trade for a quarter", "Thirteen weeks of keeping the doors open.", "", "", "You traded for a quarter.", "World ranking unlocks"),
        ("M10", "Survive a bad week", "Something will go wrong. Keep the lights on.", "", "", "You survived a bad week.", "Your credit score goes up a little"),
    ]

    public static func startLadder(_ s: inout GameState) {
        s.rest["ldr"] = .object(["done": .object([:])])
    }

    static func ladderCondition(_ id: String, _ s: GameState) -> Bool {
        switch id {
        case "M1": return stepDone("week", s)
        case "M2": return stepDone("sell", s)
        case "M3": return stepDone("staff", s)
        case "M4": return stepDone("inbox", s)
        case "M5": return stepDone("ad", s)
        case "M7": return stepDone("profit", s)
        case "M8": return stepDone("mgr", s)
        case "M9": return s.week >= 13
        case "M10":
            let since: Int = s.rest["ldr"]?["done"]["M9"]["w"].int ?? s.week
            if s.week >= since + quietWeeksForM10 { return true }
            let weeks = Reports.stored(s, .week)
            guard let hit = weeks.first(where: { r in r.group.events.contains { $0.tone == "bad" } && r.group.pnl.fines + r.group.pnl.losses > 0 }) else { return false }
            return s.week >= hit.id + 2 && s.cash >= 0
        default: return false
        }
    }

    public static func ladder(_ s: GameState) -> [LadderGoal]? {
        guard let l = s.rest["ldr"] else { return nil }
        return ladderList.map { LadderGoal(id: $0.id, title: $0.title, body: $0.body, button: $0.button, link: $0.link, pastTense: $0.past, reward: $0.reward, done: !l["done"][$0.id].isNull, unclaimed: l["done"][$0.id]["u"].int != 0) }
    }

    public static func currentLadderGoal(_ s: GameState) -> LadderGoal? { ladder(s)?.first { !$0.done && $0.id != "M10" } }

    public static func ladderPastTense(_ s: GameState, firstWeek: Int, lastWeek: Int) -> String? {
        guard let d = s.rest["ldr"]?["done"] else { return nil }
        let hit = ladderList.filter { !d[$0.id].isNull && d[$0.id]["skip"].int == 0 && d[$0.id]["w"].int >= firstWeek && d[$0.id]["w"].int <= lastWeek }
        return hit.first?.past
    }

    @discardableResult
    public static func ladderSweep(_ s: inout GameState, currency cur: Currency) -> [String] {
        guard s.rest["ldr"] != nil else { return [] }
        s.transient.ladderSweeps += 1
        var finished: [String] = []
        for g in ladderList where s.rest["ldr"]?["done"][g.id].isNull ?? true {
            guard ladderCondition(g.id, s) else {
                if goalStale(g.id, s) { skipGoal(&s, g.id); continue }
                break
            }
            var l = s.rest["ldr"] ?? .object([:])
            var d = l["done"]; d[g.id] = .object(["w": .number(Double(s.week)), "u": .number(1)]); l["done"] = d
            s.rest["ldr"] = l
            Rewards.grant(&s, source: .ladder, key: g.id, xp: PlayerLevel.ladderXP)
            Celebrations.add(&s, kind: "goal", title: g.title, detail: g.past, reward: g.reward, art: "goal." + g.id, tier: 1)
            finished.append(g.id)
        }
        return finished
    }

    static let skippableGoals: Set<String> = ["M3", "M4", "M5", "M8"]
    public static let staleWeeks = 12

    static func goalStale(_ id: String, _ s: GameState) -> Bool {
        guard skippableGoals.contains(id), let at = ladderList.firstIndex(where: { $0.id == id }), at > 0 else { return false }
        let before: JSONValue = s.rest["ldr"]?["done"][ladderList[at - 1].id] ?? .null
        return !before.isNull && s.week >= before["w"].int + staleWeeks
    }

    static func skipGoal(_ s: inout GameState, _ id: String) {
        var l = s.rest["ldr"] ?? .object([:])
        var d = l["done"]
        d[id] = .object(["w": .number(Double(s.week)), "u": .number(0), "skip": .number(1)])
        l["done"] = d
        s.rest["ldr"] = l
    }

    public static func ladderReward(_ s: inout GameState, _ id: String, _ cur: Currency) -> String {
        func each(_ f: (inout Company) -> Void) { for i in s.companies.indices where s.companies[i].status.isLive { f(&s.companies[i]) } }
        switch id {
        case "M1": s.credit = min(100, s.credit + 3); return "The bank likes a good start: your credit score is a little better."
        case "M2":
            var name = "you"
            if let i = s.companies.firstIndex(where: { $0.status.isLive }) { s.companies[i].awareness = min(100, s.companies[i].awareness + 8); name = s.companies[i].name }
            return "The local paper writes about \(name): more people know the name."
        case "M3":
            if let i = s.companies.firstIndex(where: { $0.status.isLive && !s.staff(of: $0).isEmpty }) { s.companies[i].reputation = min(100, s.companies[i].reputation + 2) }
            return "Word gets round that you hire fairly: your reputation as an employer is a little better."
        case "M4": each { $0.reputation = min(100, $0.reputation + 1) }; return "People learn they can count on you: a little better reputation."
        case "M7":
            s.credit = min(100, s.credit + 5)
            var l = s.rest["ldr"] ?? .object([:]); l["amb"] = 1; s.rest["ldr"] = l
            return "A profitable month: the bank offers you better terms."
        case "M8":
            each { $0.reputation = min(100, $0.reputation + 2) }
            var l = s.rest["ldr"] ?? .object([:]); l["classic"] = 1; s.rest["ldr"] = l
            return "A company that runs without you looks steadier: customers and suppliers think better of it."
        case "M9":
            var l = s.rest["ldr"] ?? .object([:]); l["rank"] = 1; s.rest["ldr"] = l
            return "The world ranking is open to you."
        case "M10": s.credit = min(100, s.credit + 3); return "Lenders see that you came through a hard stretch: your credit score is a little better."
        default: return ""
        }
    }

    public static func ladderFlag(_ s: GameState, _ key: String) -> Bool { s.rest["ldr"].map { $0[key].int != 0 } ?? false }
}
