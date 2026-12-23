import Foundation
import GameCore
import Countries
import Finance
import Businesses

public struct ReturnRecap: Equatable, Sendable {
    public var title: String
    public var lines: [String]
    public var happened: [String]
    public var isEmpty: Bool { lines.isEmpty }
}

public extension GameEngine {

    func delegationCounts(firstWeek: Int, lastWeek: Int) -> (total: Int, team: Int, you: Int) {
        let all = state.messages.filter { !$0.options.isEmpty && $0.companyID != 0 && $0.week >= firstWeek && $0.week <= lastWeek }
        let team = all.filter { !$0.handledBy.isEmpty || !$0.value("mgrName").isNull }.count
        return (all.count, team, all.count - team)
    }

    func delegationLine(firstWeek: Int, lastWeek: Int, period: String = "this week") -> String {
        let c = delegationCounts(firstWeek: firstWeek, lastWeek: lastWeek)
        guard c.total > 0 else { return "" }
        return "Decisions \(period): \(c.total). Handled by your team: \(c.team). Escalated to you: \(c.you)."
    }

    var seedLine: String { "Seed \(state.seed). Start a new game with this number to play the same world." }

    var gameDayNumber: Int { state.week * 7 + state.day }

    mutating func markSeen() {
        let day = gameDayNumber, competitors = Self.competitorCount(state)
        update { s, _, _ in s.rest["seen"] = .object(["d": .number(Double(day)), "cp": .number(Double(competitors))]) }
    }

    var lastSeenDay: Int? { state.rest["seen"].map { $0["d"].int } }

    internal static func competitorCount(_ s: GameState) -> Int {
        var keys = Set<String>()
        var n = 0
        for co in s.companies where co.status == .open && keys.insert(Competitors.key(co)).inserted { n += Competitors.members(s, for: co).count }
        return n
    }

    func sinceYouLeft(lastSeenDay: Int) -> ReturnRecap? {
        let s = state
        var lines: [String] = []
        var happened: [String] = []
        let passed = gameDayNumber - lastSeenDay
        let seenWeek = lastSeenDay / 7
        if passed > 0 { lines.append(passed == 1 ? "One day has passed." : "\(passed) days have passed.") }
        let expired = s.messages.filter { $0.flag("auto") && $0.status == "done" && !$0.options.isEmpty && ($0.expiresWeek ?? -1) > seenWeek && ($0.expiresWeek ?? -1) <= s.week }.count
        if expired > 0 { lines.append(expired == 1 ? "One decision ran out and took the default answer." : "\(expired) decisions ran out and took the default answer.") }
        if let before = s.rest["seen"]?["cp"], !before.isNull {
            let now = Self.competitorCount(s), was = before.int
            if now > was { lines.append(now - was == 1 ? "A new competing player has opened in your markets." : "\(now - was) new competing players have opened in your markets.") }
            if now < was { lines.append(was - now == 1 ? "A competing player has left your markets." : "\(was - now) competing players have left your markets.") }
        }
        let soon = s.messages.filter { $0.status == "open" && !$0.options.isEmpty && ($0.expiresWeek.map { $0 - s.week <= 1 } ?? false) }.count
        if soon > 0 { lines.append(soon == 1 ? "One decision expires within a week." : "\(soon) decisions expire within a week.") }
        happened = lines.filter { !$0.hasSuffix("within a week.") }
        if GameCalendar.date(week: s.week, dayOffset: s.day + 1).weekday == 5 { lines.append("Saturday trading is next: the busiest day for shops and venues.") }
        guard !lines.isEmpty else { return nil }
        return ReturnRecap(title: "Since you left", lines: Array(lines.prefix(4)), happened: happened)
    }
}
