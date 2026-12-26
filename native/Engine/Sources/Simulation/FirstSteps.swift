import Foundation
import GameCore
import Finance
import Businesses

public enum FirstSteps {
    public enum Step: String, CaseIterable, Sendable {
        case openBusiness, setPrice, nextDay, firstSale, hire

        public var title: String {
            switch self {
            case .openBusiness: return "Open your first business"
            case .setPrice: return "Set your prices"
            case .nextDay: return "Press Next day"
            case .firstSale: return "Make your first sale"
            case .hire: return "Hire your first worker"
            }
        }

        public var why: String {
            switch self {
            case .openBusiness: return "Pick a trade and a place. Your business is where the money comes from."
            case .setPrice: return "Each product shows the local price range. Stay near it to sell well."
            case .nextDay: return "Next day runs your business for one day and shows what happened."
            case .firstSale: return "The first customer who pays puts money in your account."
            case .hire: return "You are working alone. A worker lets you serve more customers."
            }
        }

        public var action: String {
            switch self {
            case .openBusiness: return "Start a business"
            case .setPrice: return "Set prices"
            case .nextDay, .firstSale: return "Next day"
            case .hire: return "Hire a worker"
            }
        }

        public var link: String? {
            switch self {
            case .openBusiness: return "company"
            case .setPrice: return "sales"
            case .nextDay, .firstSale: return nil
            case .hire: return "hire"
            }
        }

        var keepsCardOpen: Bool { self != .nextDay && self != .firstSale }

        public var xp: Int { self == .firstSale ? FirstSale.xp : FirstSteps.xp }
        public var gold: Int { self == .firstSale ? 0 : FirstSteps.gold }
    }

    public static let storeKey = "first"
    public static let giveUpWeek = 26
    public static let experiencedLevel = 10
    public static let experiencedCompanies = 2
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

    public static func isDone(_ step: Step, _ s: GameState) -> Bool {
        switch step {
        case .openBusiness: return s.companies.contains { (c: Company) -> Bool in c.status == .open }
        case .setPrice: return PlayerGoals.stepDone("sell", s)
        case .nextDay: return s.week > 0 || s.day > 0
        case .firstSale: return FirstSale.claimed(s) || FirstSale.happened(s)
        case .hire: return PlayerGoals.stepDone("staff", s)
        }
    }

    public static func lines(_ s: GameState) -> [Line] {
        let claimed: Set<String> = claimedIDs(s)
        return Step.allCases.map { (st: Step) -> Line in
            Line(step: st, done: isDone(st, s), claimed: claimed.contains(st.rawValue), xp: st.xp, gold: st.gold)
        }
    }

    public static func ready(_ s: GameState) -> [Line] { lines(s).filter { (l: Line) -> Bool in l.ready } }

    public static func isExperienced(_ s: GameState) -> Bool {
        PlayerLevel.info(s).level >= experiencedLevel || s.companies.filter { (c: Company) -> Bool in c.status == .open }.count >= experiencedCompanies
    }

    public static func isVisible(_ s: GameState) -> Bool {
        guard s.rest[storeKey]?["off"].int != 1, !isExperienced(s) else { return false }
        let claimed: Set<String> = claimedIDs(s)
        if Step.allCases.allSatisfy({ (st: Step) -> Bool in claimed.contains(st.rawValue) }) { return false }
        return s.week < giveUpWeek || Step.allCases.contains { (st: Step) -> Bool in st.keepsCardOpen && !claimed.contains(st.rawValue) && isDone(st, s) }
    }

    public static func owesLeftovers(_ s: GameState) -> Bool {
        claimedIDs(s).count < Step.allCases.count && isExperienced(s) && !ready(s).isEmpty
    }

    public static func payLeftovers(_ s: inout GameState) {
        guard owesLeftovers(s) else { return }
        for line in ready(s) { claim(&s, step: line.step) }
    }

    public static func goldNewlyPaid(from before: GameState, to after: GameState) -> [Step] {
        Step.allCases.filter { (st: Step) -> Bool in
            st.gold > 0 && !RewardLedger.isPaid(before, source: .firstStep, key: st.rawValue)
                && RewardLedger.isPaid(after, source: .firstStep, key: st.rawValue)
        }
    }

    public static func sync(_ s: inout GameState) {
        guard Tutorial.isComplete(s) else { return }
        guard s.rest[storeKey]?["off"].int != 1, Step.allCases.allSatisfy({ (st: Step) -> Bool in claimedIDs(s).contains(st.rawValue) }) else { return }
        var root: JSONValue = s.rest[storeKey] ?? .object([:])
        root["off"] = .number(1)
        s.rest[storeKey] = root
    }

    @discardableResult
    public static func claim(_ s: inout GameState, step: Step) -> Result {
        guard isDone(step, s), !claimedIDs(s).contains(step.rawValue) else { return .notReady }
        var root: JSONValue = s.rest[storeKey] ?? .object([:])
        root["c"] = .array(root["c"].array + [.string(step.rawValue)])
        s.rest[storeKey] = root
        let paid: RewardGrant? = Rewards.grant(&s, source: .firstStep, key: step.rawValue, xp: step.xp, gold: step.gold)
        sync(&s)
        guard let paid else { return .notReady }
        return .claimed(step: step, title: step.title, xp: paid.xp, gold: paid.gold)
    }
}

public extension GameEngine {
    var firstSteps: [FirstSteps.Line] { FirstSteps.lines(state) }
    var firstStepsVisible: Bool { FirstSteps.isVisible(state) }
    var firstStepsReady: [FirstSteps.Line] { FirstSteps.ready(state) }
    var owesFirstStepLeftovers: Bool { FirstSteps.owesLeftovers(state) }

    @discardableResult
    mutating func claimFirstStep(_ step: FirstSteps.Step) -> FirstSteps.Result {
        var r: FirstSteps.Result = .notReady
        update { s, _, _ in r = FirstSteps.claim(&s, step: step) }
        return r
    }
}
