import Countries
import Foundation
import GameCore
import Businesses

public struct LoginStreak: Codable, Equatable, Sendable {
    public var count: Int
    public var best: Int
    public var lastDay: Int

    public init(count: Int = 0, best: Int = 0, lastDay: Int = 0) {
        self.count = count; self.best = best; self.lastDay = lastDay
    }
}

public struct LoginReward: Equatable, Sendable {
    public var gold: Int
    public var boxes: Int
    public var text: String
}

public enum LoginStreakRules {
    public static let boxEvery = 7
    public static let forgivenGap = 7

    public static func reward(day n: Int) -> LoginReward {
        let gold = min(3, 1 + n / 10)
        let box = n > 0 && n % boxEvery == 0
        return LoginReward(gold: gold, boxes: box ? 1 : 0,
                           text: "Day \(n): +\(gold) gold" + (box ? " and a Season box" : ""))
    }

    public static func open(_ st: LoginStreak, today: Int) -> (streak: LoginStreak, reward: LoginReward?) {
        guard today > st.lastDay else { return (st, nil) }
        var n = st
        if st.lastDay == 0 {
            n.count = 1
        } else if today - st.lastDay <= forgivenGap {
            n.count = st.count + 1
        } else {
            n.count = max(1, st.count / 2) + 1
        }
        n.best = max(st.best, n.count)
        n.lastDay = today
        return (n, reward(day: n.count))
    }

    public static func today(serverBacked: Bool, zone: TimeZone = .current, local: Date = Date(), uptime: TimeInterval = ProcessInfo.processInfo.systemUptime) -> Int {
        let now = TrustedClock.now(local: local, uptime: uptime)
        let shift = serverBacked ? 0 : TimeInterval(zone.secondsFromGMT(for: now))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? calendar.timeZone
        return calendar.ordinality(of: .day, in: .era, for: now.addingTimeInterval(shift)) ?? 0
    }

    public static func openedToday(_ st: LoginStreak, today: Int) -> Bool { st.lastDay == today }

    public static func daysToBox(_ st: LoginStreak) -> Int {
        let r = st.count % boxEvery
        return r == 0 ? boxEvery : boxEvery - r
    }
}

public struct RaceEntry: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var growth: Double
    public var isYou: Bool
    public var weeks: Int?

    public init(id: String, name: String, growth: Double, isYou: Bool = false, weeks: Int? = nil) {
        self.id = id; self.name = name; self.growth = growth; self.isYou = isYou; self.weeks = weeks
    }

    public var grewLine: String? { weeks.map { "Grew \(Figures.counted($0, "week", "weeks"))" } }
}

public struct WaitingFriend: Codable, Equatable, Identifiable, Sendable {
    public var playerID: String
    public var name: String
    public var weeks: Int
    public var needWeeks: Int
    public var days: Int
    public var needDays: Int

    public var id: String { playerID }

    public init(playerID: String, name: String, weeks: Int, needWeeks: Int, days: Int, needDays: Int) {
        self.playerID = playerID; self.name = name; self.weeks = weeks; self.needWeeks = needWeeks; self.days = days; self.needDays = needDays
    }

    public var line: String { "\(name), your friend, is not counted yet: \(weeks) of \(needWeeks) game weeks, \(days) of \(needDays) days." }
}

public struct RaceStake: Codable, Equatable, Sendable {
    public var week: Int
    public var stake: Int
    public var entrants: Int
    public var gold: Int
    public var joined: Bool
    public var open: Bool
    public var paid: Bool
    public var names: [String]

    public init(week: Int, stake: Int, entrants: Int, gold: Int, joined: Bool, open: Bool, paid: Bool, names: [String]) {
        self.week = week; self.stake = stake; self.entrants = entrants; self.gold = gold; self.joined = joined; self.open = open; self.paid = paid; self.names = names
    }

    public var title: String { "\(stake) gold from each, winner takes all" }

    public var rule: String {
        "You stake \(stake) gold, and whoever in the pot grows most per game week this week, not counting money bought with gold, wins it all; with no single winner every stake comes back."
    }

    public var standing: String {
        if joined { return entrants < 2 ? "You are in. Your gold comes back if nobody joins." : "You are in. \(gold) gold from \(entrants) players." }
        if !open { return "Stakes open Sunday to Tuesday." }
        return entrants == 0 ? "Put up the first stake this week." : "\(Figures.counted(entrants, "player", "players")) in, \(gold) gold."
    }

    public var canJoin: Bool { open && !joined }
    public var canSettle: Bool { joined && !paid }
}

public enum FriendRace {
    public static let rewardGold = [3, 2, 1]

    public static func week(ofDay day: Int) -> Int { day / 7 }

    public static func movedThisMonth(_ moved: Int?) -> String? {
        guard let m = moved, m != 0 else { return nil }
        return (m > 0 ? "Up " : "Down ") + Figures.counted(abs(m), "place", "places") + " this month"
    }

    public static func perWeek(_ total: Double, weeks: Int) -> Double { total / Double(max(1, weeks)) }

    public static let fewestRaceWeeks = 4

    public static func raceAverage(_ total: Double, weeks: Int) -> Double { total / Double(max(fewestRaceWeeks, weeks)) }

    public static func growth(base: Double, now: Double, bought: Double = 0) -> Double {
        let start: Double = base + max(0, bought)
        guard base > 0, now.isFinite else { return 0 }
        return ((now - start) / start * 10_000).rounded() / 10_000
    }

    public static func standings(_ entries: [RaceEntry]) -> [RaceEntry] {
        entries.sorted { a, b in
            if a.growth != b.growth { return a.growth > b.growth }
            return a.name != b.name ? a.name < b.name : a.id < b.id
        }
    }

    public static func place(of id: String, in entries: [RaceEntry]) -> Int? {
        standings(entries).firstIndex { $0.id == id }.map { $0 + 1 }
    }

    public static func reward(place: Int?, racers: Int) -> Int {
        guard let p = place, p >= 1, p <= rewardGold.count, p < racers else { return 0 }
        return rewardGold[p - 1]
    }
}

public enum ChallengeGoal: String, CaseIterable, Sendable {
    case growth, sales

    public var title: String { self == .growth ? "Most profit" : "Most sales" }
    public var note: String { self == .growth ? "Whose net worth grows more per game week" : "Who sells more units per game week" }
}

public enum ChallengeStanding: Equatable, Sendable {
    case sent, incoming, upcoming, ahead, behind, level, deciding, won, lost, draw, closed
}

public struct FriendChallenge: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var id: String
    public var friendID: String
    public var friendName: String
    public var goal: String
    public var status: String
    public var week: Int?
    public var sentByMe: Bool
    public var started: Bool
    public var ended: Bool
    public var yours: Double?
    public var theirs: Double?
    public var result: String
    public var gold: Int

    public init(id: String, friendID: String, friendName: String, goal: String, status: String, week: Int? = nil, sentByMe: Bool,
                started: Bool = false, ended: Bool = false, yours: Double? = nil, theirs: Double? = nil, result: String = "", gold: Int = 0) {
        self.id = id; self.friendID = friendID; self.friendName = friendName; self.goal = goal; self.status = status; self.week = week
        self.sentByMe = sentByMe; self.started = started; self.ended = ended; self.yours = yours; self.theirs = theirs; self.result = result; self.gold = gold
    }

    public var kind: ChallengeGoal { ChallengeGoal(rawValue: goal) ?? .growth }
    public var isOpen: Bool { status == "pending" || status == "accepted" }

    public var standing: ChallengeStanding {
        switch status {
        case "pending": return sentByMe ? .sent : .incoming
        case "accepted":
            if ended { return .deciding }
            if !started { return .upcoming }
            let mine = yours ?? 0, other = theirs ?? 0
            return mine > other ? .ahead : (mine < other ? .behind : .level)
        case "done": return result == "won" ? .won : (result == "lost" ? .lost : .draw)
        default: return .closed
        }
    }
}

public enum ChallengeRules {
    public static func open(with friendID: String, in list: [FriendChallenge]) -> FriendChallenge? {
        list.first { $0.friendID.lowercased() == friendID.lowercased() && $0.isOpen }
    }

    public static func ordered(_ list: [FriendChallenge]) -> [FriendChallenge] {
        func rank(_ c: FriendChallenge) -> Int {
            if c.gold > 0 { return 0 }
            if c.standing == .incoming { return 1 }
            return c.isOpen ? 2 : 3
        }
        return list.enumerated().sorted { rank($0.element) != rank($1.element) ? rank($0.element) < rank($1.element) : $0.offset < $1.offset }.map { $0.element }
    }
}

public enum CompareLead: Equatable, Sendable {
    case mine, theirs, none

    public static func of(_ mine: Double?, _ theirs: Double?) -> CompareLead {
        guard let a = mine, let b = theirs, a.isFinite, b.isFinite, a != b else { return .none }
        return a > b ? .mine : .theirs
    }
}

public enum GiftRules {
    public static func canSend(lastSentDay: Int, today: Int) -> Bool { lastSentDay != today }

    public static func arrivalText(from name: String, item: String) -> String {
        "\(name) sent you \(item) from their cabinet."
    }
}

public struct GoalState: Codable, Equatable, Sendable {
    public var week: Int
    public var target: Double
    public var total: Double
    public var reward: String
    public var met: Bool { total >= target }
}

public enum SharedGoalRules {
    public static let unitsPerMember = 300.0
    public static let rewards = ["gold.backdrop.slate", "gold.backdrop.fog", "gold.trade.pewter", "outfit.charcoal"]

    public static func target(members: Int) -> Double { unitsPerMember * Double(max(2, members)) }

    public static func contribution(_ s: GameState) -> Double {
        s.companies.filter { $0.status == .open }.reduce(0) { $0 + $1.lastWeekUnits }.rounded()
    }

    public static func reward(week: Int, owned: Set<String>) -> String? {
        guard !rewards.isEmpty else { return nil }
        let start = ((week % rewards.count) + rewards.count) % rewards.count
        for i in 0..<rewards.count {
            let id = rewards[(start + i) % rewards.count]
            if !owned.contains(id) { return id }
        }
        return nil
    }

    public static func state(week: Int, members: Int, contributions: [Double], owned: Set<String>) -> GoalState {
        GoalState(week: week, target: target(members: members), total: contributions.reduce(0, +), reward: reward(week: week, owned: owned) ?? "")
    }
}

public struct RichRival: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var netWorth: Double
    public var isReal: Bool
    public var visible: Bool

    public init(id: String, name: String, netWorth: Double, isReal: Bool, visible: Bool) {
        self.id = id; self.name = name; self.netWorth = netWorth; self.isReal = isReal; self.visible = visible
    }
}

public enum RichPass {
    static let key = "rpass"

    public static func passed(before: Double, now: Double, rivals: [RichRival], notified: Set<String>) -> [RichRival] {
        guard before.isFinite, now.isFinite, now > before else { return [] }
        return rivals.filter { $0.isReal && !notified.contains($0.id) && $0.netWorth >= before && $0.netWorth < now }
            .sorted { $0.netWorth != $1.netWorth ? $0.netWorth > $1.netWorth : $0.id < $1.id }
    }

    public static func myNotice(_ list: [RichRival]) -> String? {
        guard let first = list.first else { return nil }
        let name = first.visible ? first.name : "a player"
        if list.count == 1 { return "You passed \(name) in net worth." }
        return "You passed \(name) and \(list.count - 1) more \(list.count == 2 ? "player" : "players") in net worth."
    }

    public static func theirNotice(passer name: String, visible: Bool) -> String {
        "\(visible ? name : "A player") passed you in net worth."
    }
}

public extension GameEngine {
    mutating func notePassedPlayers(_ rivals: [RichRival], netWorth now: Double) -> [RichRival] {
        let st = state.rest[RichPass.key] ?? .null
        guard !st["nw"].isNull else {
            update { s, _, _ in s.rest[RichPass.key] = .object(["nw": .number(now), "seen": .array([])]) }
            return []
        }
        let seen = Set(st["seen"].array.map { $0.string })
        let found = RichPass.passed(before: st["nw"].double, now: now, rivals: rivals, notified: seen)
        update { s, _, _ in
            s.rest[RichPass.key] = .object(["nw": .number(max(st["nw"].double, now)), "seen": .array((Array(seen) + found.map { $0.id }).sorted().map { .string($0) })])
        }
        return found
    }
}
