import Foundation
import GameCore
import Businesses
import LateGame
import Events

public enum YearGoalKind: String, Codable, CaseIterable, Sendable {
    case chain, country, profit, noLosers, directors, grow

    public var trophyID: String { "yg_" + rawValue }

    public var points: Int {
        switch self {
        case .chain, .country: return 4
        case .profit, .noLosers: return 3
        case .directors, .grow: return 2
        }
    }
}

public struct YearGoalOption: Equatable, Sendable, Identifiable {
    public var id: String { kind.rawValue }
    public var kind: YearGoalKind
    public var title: String
    public var detail: String
    public var unlockName: String?
    public var unlockID: String?
    public var boardAsks: Bool
    public var from: Double = 0
    public var target: Double = 0
    public var trophyWon: Bool = false
}

public struct YearGoalRecord: Codable, Equatable, Sendable, Identifiable {
    public var id: String { kind.rawValue }
    public var kind: YearGoalKind
    public var title: String
    public var target: Double
    public var done = false
    public var got: Double? = nil
    public var logo: String? = nil
}

public struct YearGoalResult: Codable, Equatable, Sendable {
    public var year: Int
    public var goals: [YearGoalRecord]
    public var points: Int
    public var unlocked: [String]
    public var seen = false
    public var reached: Int { goals.filter(\.done).count }
}

struct YearGoalState: Codable, Equatable {
    var year: Int? = nil
    var picked: [YearGoalRecord] = []
    var result: YearGoalResult? = nil
}

public struct GroupYearGoalsRead: Equatable, Sendable {
    public var year: Int
    public var companies: Int
    public var picked: [YearGoalRecord]
    public var options: [YearGoalOption]
    public var result: YearGoalResult?
    public var progress: [String: YearGoalProgress] = [:]
    public var daysLeft: Int = 0
    public var canPick: Bool { picked.isEmpty && companies >= GroupYearGoals.minimumCompanies && options.count >= GroupYearGoals.fewest }
}

public struct YearGoalProgress: Equatable, Sendable {
    public var now: Double
    public var target: Double
    public var fraction: Double
}

public enum GroupYearGoals {
    public static let minimumCompanies = 2
    public static let fewest = 2
    public static let most = 3
    static let key = "gyg"
    static let growth = 1.15
    static let moreCompanies = 2

    static func load(_ s: GameState) -> YearGoalState { Reports.read(s.rest[key], as: YearGoalState.self) ?? YearGoalState() }
    static func save(_ s: inout GameState, _ value: YearGoalState) { s.rest[key] = Reports.write(value) }

    static func year(_ s: GameState) -> Int { GameCalendar.date(week: s.week, dayOffset: s.day).year }

    static func open(_ s: GameState) -> [Company] { s.companies.filter { $0.status == .open } }

    static func lastYearProfit(_ s: GameState) -> Double { open(s).reduce(0) { $0 + $1.activity.totals.profit(.lastYear) } }

    static func offered(_ s: GameState, gaps: Int, data: GameData) -> [YearGoalRecord] {
        let live = open(s)
        guard live.count >= minimumCompanies else { return [] }
        var out: [YearGoalRecord] = []
        if gaps > 0 { out.append(YearGoalRecord(kind: .chain, title: "Fill a gap in your chain", target: Double(gaps))) }
        let last = lastYearProfit(s)
        if last > 0 { out.append(YearGoalRecord(kind: .profit, title: "Grow group profit by 15\u{2009}%", target: (last * growth).rounded())) }
        out.append(YearGoalRecord(kind: .noLosers, title: "Every company makes money", target: 0))
        out.append(YearGoalRecord(kind: .country, title: "Open in a new country", target: Double(Abroad.foreignCountries(s).count)))
        out.append(YearGoalRecord(kind: .grow, title: "Run \(live.count + moreCompanies) companies", target: Double(live.count + moreCompanies)))
        let filled = Directors.roles.filter { s.hasHeadOffice($0) }.count
        if Headquarters.unlocked(s, Directors.finance, data) && filled < Directors.roles.count {
            out.append(YearGoalRecord(kind: .directors, title: "Fill all three director seats", target: Double(Directors.roles.count)))
        }
        return out
    }

    static func detail(_ goal: YearGoalRecord, _ s: GameState, gaps: [String]) -> String {
        switch goal.kind {
        case .chain:
            let names = gaps.prefix(2).map { $0.lowercased() }.joined(separator: " and ")
            return gaps.count > 2 ? "Close one of your \(gaps.count) gaps, such as \(names)" : "Close the \(names) \(gaps.count == 1 ? "gap" : "gaps")"
        case .profit: return "More than last year, across every company"
        case .noLosers:
            let losers = open(s).filter { $0.activity.totals.profit(.lastYear) < 0 }.count
            return losers == 0 ? "No company ends the year with a loss" : "\(losers) lost money last year"
        case .country: return "One country more than today"
        case .grow: return "Open or buy your way there"
        case .directors:
            let free = Directors.roles.count - Directors.roles.filter { s.hasHeadOffice($0) }.count
            return free == 1 ? "1 seat is free" : "\(free) seats are free"
        }
    }

    static func measure(_ kind: YearGoalKind, _ s: GameState, gaps: Int) -> Double {
        let live = open(s)
        switch kind {
        case .chain: return Double(gaps)
        case .profit: return live.reduce(0) { $0 + $1.activity.totals.profit(.year) }.rounded()
        case .noLosers: return Double(live.filter { $0.activity.totals.profit(.year) <= 0 }.count)
        case .country: return Double(Abroad.foreignCountries(s).count)
        case .grow: return Double(live.count)
        case .directors: return Double(Directors.roles.filter { s.hasHeadOffice($0) }.count)
        }
    }

    static func reached(_ goal: YearGoalRecord, _ s: GameState, gaps: Int) -> Bool {
        let got = measure(goal.kind, s, gaps: gaps)
        switch goal.kind {
        case .chain: return got < goal.target
        case .profit, .grow, .directors: return got >= goal.target
        case .noLosers: return !open(s).isEmpty && got == 0
        case .country: return got > goal.target
        }
    }

    static func progress(_ goal: YearGoalRecord, _ s: GameState, gaps: Int) -> YearGoalProgress {
        let got: Double = measure(goal.kind, s, gaps: gaps)
        func made(_ now: Double, _ target: Double) -> YearGoalProgress {
            YearGoalProgress(now: now, target: target, fraction: target > 0 ? min(1, max(0, now / target)) : 0)
        }
        switch goal.kind {
        case .chain: return made(max(0, goal.target - got), 1)
        case .profit, .grow, .directors: return made(got, goal.target)
        case .noLosers: return made(Double(open(s).count) - got, Double(open(s).count))
        case .country: return made(max(0, got - goal.target), 1)
        }
    }

    static func daysLeft(_ s: GameState) -> Int {
        let now: Int = year(s)
        var week: Int = s.week
        var day: Int = s.day
        var left: Int = 0
        while left < 800, GameCalendar.date(week: week, dayOffset: day).year == now {
            left += 1
            day += 1
            if day > 6 { day = 0; week += 1 }
        }
        return left
    }

    static func lockedLogos(_ s: GameState) -> [LogoCatalogue.Logo] {
        let owned = Set((s.rest["logos"] ?? .null).array.map(\.string))
        return LogoCatalogue.all.filter { logo in
            if case .box = logo.source { return !owned.contains(logo.id) }
            return false
        }
    }

    static func close(_ s: inout GameState, gaps: Int) {
        var value = load(s)
        guard value.year == year(s), !value.picked.isEmpty else { return }
        let goals = value.picked.map { (goal: YearGoalRecord) -> YearGoalRecord in
            var graded = goal
            graded.done = reached(goal, s, gaps: gaps)
            graded.got = measure(goal.kind, s, gaps: gaps)
            return graded
        }
        let done = goals.filter(\.done)
        let points = done.reduce(0) { $0 + $1.kind.points }
        for index in s.companies.indices where s.companies[index].status == .open && points > 0 {
            s.companies[index].reputation = min(100, s.companies[index].reputation + Double(points))
        }
        let locked: [String] = lockedLogos(s).map(\.id)
        var unlocked: [String] = []
        if done.allSatisfy({ $0.logo == nil }) {
            unlocked = Array(locked.prefix(done.count))
        } else {
            for goal in done {
                guard let named = goal.logo else { continue }
                if locked.contains(named), !unlocked.contains(named) { unlocked.append(named) }
                else if let spare = locked.first(where: { !unlocked.contains($0) && !done.compactMap(\.logo).contains($0) }) { unlocked.append(spare) }
            }
        }
        if !unlocked.isEmpty {
            s.rest["logos"] = .array((s.rest["logos"] ?? .null).array + unlocked.map { .string($0) })
        }
        for goal in done { Trophies.grant(&s, id: goal.kind.trophyID, text: "\(goal.title), \(year(s)).") }
        value.result = YearGoalResult(year: year(s), goals: goals, points: points, unlocked: unlocked)
        value.year = nil
        value.picked = []
        save(&s, value)
        s.addMessage(kind: MessageKind.info, from: "Your group", title: "\(year(s)) is over",
                     body: "\(done.count) of \(goals.count) goals reached." + (points > 0 ? " Your good name went up \(points) points in every company." : " Missed goals cost nothing."),
                     tone: done.isEmpty ? "n" : "good")
    }
}

public extension GameEngine {
    internal var chainGapNames: [String] {
        var seen = Set<GoodID>()
        return groupChain().nodes.flatMap(\.needs).filter { $0.state == .gap && seen.insert($0.good).inserted }.map(\.name)
    }

    internal var chainGapCount: Int { chainGapNames.count }

    func groupYearGoals() -> GroupYearGoalsRead {
        let value = GroupYearGoals.load(state)
        let year = GroupYearGoals.year(state)
        let picked = value.year == year ? value.picked : []
        var options: [YearGoalOption] = []
        if picked.isEmpty {
            let gaps = chainGapNames
            let offered = GroupYearGoals.offered(state, gaps: gaps.count, data: data)
            let logos = GroupYearGoals.lockedLogos(state)
            let won = Set(Trophies.entries(state).filter { $0.reachedWeek != nil }.map(\.id))
            options = offered.enumerated().map { index, goal in
                let logo = index < logos.count ? logos[index] : nil
                return YearGoalOption(kind: goal.kind, title: goal.title, detail: GroupYearGoals.detail(goal, state, gaps: gaps),
                                      unlockName: logo?.name, unlockID: logo?.id, boardAsks: index == 0,
                                      from: goal.kind == .profit ? GroupYearGoals.lastYearProfit(state).rounded() : 0, target: goal.target,
                                      trophyWon: won.contains(goal.kind.trophyID))
            }
        }
        var progress: [String: YearGoalProgress] = [:]
        if !picked.isEmpty {
            let gaps = chainGapCount
            for goal in picked { progress[goal.id] = GroupYearGoals.progress(goal, state, gaps: gaps) }
        }
        return GroupYearGoalsRead(year: year, companies: GroupYearGoals.open(state).count, picked: picked, options: options, result: value.result,
                                  progress: progress, daysLeft: picked.isEmpty ? 0 : GroupYearGoals.daysLeft(state))
    }

    @discardableResult
    mutating func setYearGoals(_ kinds: [YearGoalKind]) -> Bool {
        let gaps = chainGapCount
        var done = false
        update { s, data, _ in
            var value = GroupYearGoals.load(s)
            let year = GroupYearGoals.year(s)
            guard value.year != year || value.picked.isEmpty else { return }
            let logos = GroupYearGoals.lockedLogos(s)
            let picked = GroupYearGoals.offered(s, gaps: gaps, data: data).enumerated().map { index, goal -> YearGoalRecord in
                var named = goal
                named.logo = index < logos.count ? logos[index].id : nil
                return named
            }.filter { kinds.contains($0.kind) }
            guard picked.count == kinds.count, picked.count >= GroupYearGoals.fewest, picked.count <= GroupYearGoals.most else { return }
            value.year = year
            value.picked = picked
            GroupYearGoals.save(&s, value)
            done = true
        }
        return done
    }

    mutating func markYearGoalResultSeen() {
        update { s, _, _ in
            var value = GroupYearGoals.load(s)
            value.result?.seen = true
            GroupYearGoals.save(&s, value)
        }
    }

    mutating func closeYearGoals() {
        let gaps = chainGapCount
        update { s, _, _ in GroupYearGoals.close(&s, gaps: gaps) }
    }
}
