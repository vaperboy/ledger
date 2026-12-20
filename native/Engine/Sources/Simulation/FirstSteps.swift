import Foundation
import GameCore
import Finance
import Businesses

public enum FirstSteps {
    public enum Step: String, CaseIterable, Sendable {
        case openBusiness, hire, setPrice, weeklyProfit, repayInstalment

        public var title: String {
            switch self {
            case .openBusiness: return "Open a business"
            case .hire: return "Hire someone"
            case .setPrice: return "Set a price"
            case .weeklyProfit: return "Make a profit in a week"
            case .repayInstalment: return "Repay a loan instalment"
            }
        }

        public var link: String {
            switch self {
            case .openBusiness: return "company"
            case .hire: return "hire"
            case .setPrice: return "sales"
            case .weeklyProfit: return "company"
            case .repayInstalment: return "bank"
            }
        }
    }

    public static let storeKey = "first"
    public static let giveUpWeek = 26
    public static let xp: Int = PlayMissions.rewardXP(.day, .hard)
    public static let gold: Int = PlayMissions.rewardGold(.day, .easy)

    public struct Line: Equatable, Sendable, Identifiable {
        public var step: Step
        public var done: Bool
        public var claimed: Bool
        public var xp: Int
        public var gold: Int
        public init(step: Step, done: Bool, claimed: Bool, xp: Int, gold: Int) {
            self.step = step
            self.done = done
            self.claimed = claimed
            self.xp = xp
            self.gold = gold
        }
        public var id: String { step.rawValue }
        public var title: String { step.title }
        public var ready: Bool { done && !claimed }
    }

    public enum Result: Equatable, Sendable {
        case claimed(step: Step, title: String, xp: Int, gold: Int)
        case notReady
    }

    static func claimedIDs(_ s: GameState) -> Set<String> {
        Set((s.rest[storeKey]?["c"].array ?? []).map { (v: JSONValue) -> String in v.string })
    }

    static func weeklyProfitSeen(_ s: GameState) -> Bool {
        (s.rest[StateKey.reports]?[ReportKind.week.storeKey] ?? .null).array.lazy.compactMap { (v: JSONValue) -> PeriodReport? in Reports.read(v, as: PeriodReport.self) }
            .contains { (r: PeriodReport) -> Bool in r.group.pnl.netProfit > 0 }
    }

    static func instalmentPaid(_ s: GameState) -> Bool {
        if s.rest[storeKey]?["lr"].int == 1 { return true }
        return s.loans.contains { (l: Loan) -> Bool in
            Banking.paidThroughMonth(l) != nil || (l.originalAmount > 0 && l.balance < l.originalAmount - 0.5)
        }
    }

    public static func isDone(_ step: Step, _ s: GameState) -> Bool {
        switch step {
        case .openBusiness: return s.companies.contains { (c: Company) -> Bool in c.status == .open }
        case .hire: return PlayerGoals.stepDone("staff", s)
        case .setPrice: return PlayerGoals.stepDone("sell", s)
        case .weeklyProfit: return weeklyProfitSeen(s)
        case .repayInstalment: return instalmentPaid(s)
        }
    }

    public static func lines(_ s: GameState) -> [Line] {
        let claimed: Set<String> = claimedIDs(s)
        return Step.allCases.map { (st: Step) -> Line in
            Line(step: st, done: isDone(st, s), claimed: claimed.contains(st.rawValue), xp: xp, gold: gold)
        }
    }

    public static func ready(_ s: GameState) -> [Line] { lines(s).filter { (l: Line) -> Bool in l.ready } }

    public static func isVisible(_ s: GameState) -> Bool {
        guard Tutorial.isComplete(s), s.rest[storeKey]?["off"].int != 1 else { return false }
        let claimed: Set<String> = claimedIDs(s)
        if Step.allCases.allSatisfy({ (st: Step) -> Bool in claimed.contains(st.rawValue) }) { return false }
        return s.week < giveUpWeek || Step.allCases.contains { (st: Step) -> Bool in !claimed.contains(st.rawValue) && isDone(st, s) }
    }

    public static func sync(_ s: inout GameState) {
        guard Tutorial.isComplete(s) else { return }
        var root: JSONValue = s.rest[storeKey] ?? .object([:])
        if root["lr"].int != 1, instalmentPaid(s) || (root["ls"].int == 1 && s.loans.isEmpty) { root["lr"] = .number(1) }
        if root["ls"].int != 1, !s.loans.isEmpty { root["ls"] = .number(1) }
        if root["off"].int != 1, Step.allCases.allSatisfy({ (st: Step) -> Bool in claimedIDs(s).contains(st.rawValue) }) { root["off"] = .number(1) }
        if s.rest[storeKey] != root, !(s.rest[storeKey] == nil && root.object.isEmpty) { s.rest[storeKey] = root }
    }

    @discardableResult
    public static func claim(_ s: inout GameState, step: Step) -> Result {
        guard isDone(step, s), !claimedIDs(s).contains(step.rawValue) else { return .notReady }
        var root: JSONValue = s.rest[storeKey] ?? .object([:])
        root["c"] = .array(root["c"].array + [.string(step.rawValue)])
        s.rest[storeKey] = root
        let paid: RewardGrant? = Rewards.grant(&s, source: .firstStep, key: step.rawValue, xp: xp, gold: gold)
        sync(&s)
        guard let paid else { return .notReady }
        return .claimed(step: step, title: step.title, xp: paid.xp, gold: paid.gold)
    }
}

public extension GameEngine {
    var firstSteps: [FirstSteps.Line] { FirstSteps.lines(state) }
    var firstStepsVisible: Bool { FirstSteps.isVisible(state) }
    var firstStepsReady: [FirstSteps.Line] { FirstSteps.ready(state) }

    @discardableResult
    mutating func claimFirstStep(_ step: FirstSteps.Step) -> FirstSteps.Result {
        var r: FirstSteps.Result = .notReady
        update { s, _, _ in r = FirstSteps.claim(&s, step: step) }
        return r
    }
}
