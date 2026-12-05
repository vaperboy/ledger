import Foundation
import GameCore

public enum HeldMoneyMigration {
    public static func released(_ state: [String: JSONValue]) -> [String: JSONValue] {
        var s = state
        guard let held = s[StateKey.heldMoney] else { return s }
        s[StateKey.heldMoney] = nil
        let legacy = !held.isNull && held["v"].isNull
        if legacy { s[StateKey.weekWorkedOutUntil] = .number(Double((s["week"]?.int ?? 0) + 1)) }
        if ["rows", "co", "msgs", "news"].allSatisfy({ held[$0].array.isEmpty }) { return s }
        let week = s["week"]?.int ?? 0, day = s["day"]?.int ?? 0
        let pooled = s["pool"] == .bool(true)
        var cash = s["cash"]?.double ?? 0
        var flow = s["flow"]?.object ?? [:]
        var statement = s["log"]?.array ?? []
        var companies = s["cos"]?.array ?? []

        for row in held["rows"].array {
            let amount = row["a"].double
            guard amount != 0 else { continue }
            cash += amount
            flow["me"] = .number((flow["me"]?.double ?? 0) + amount)
            statement.insert(.object(StatementLine(week: week, day: day, amount: jsRound(amount), label: row["l"].string, companyID: row["co"].int, balanceAfter: jsRound(cash)).raw), at: 0)
        }

        for entry in held["co"].array {
            let id = entry[0].int
            guard let i = companies.firstIndex(where: { $0["id"].int == id }), case .object(var co) = companies[i] else { continue }
            let left = unreleased(entry, today: week * 7 + day, weekStart: legacy ? week * 7 : entry[3].int)
            guard left != 0 else { continue }
            if pooled { cash += left } else { co["cash"] = .number((co["cash"]?.double ?? 0) + left) }
            co["sur"] = .number(max(0, (co["sur"]?.double ?? 0) + left))
            companies[i] = .object(co)
            flow["co\(id)"] = .number((flow["co\(id)"]?.double ?? 0) + left)
        }

        var inbox = s["inbox"]?.array ?? []
        for x in held["msgs"].array.reversed() { inbox.insert(x["m"], at: 0) }
        var news = s[StateKey.news]?.array ?? []
        for x in held["news"].array.reversed() { news.insert(x["n"], at: 0) }

        s["cash"] = .number(cash)
        s["flow"] = .object(flow)
        s["log"] = .array(statement)
        s["cos"] = .array(companies)
        s["inbox"] = .array(inbox)
        if !news.isEmpty { s[StateKey.news] = .array(news) }
        return s
    }

    static func unreleased(_ entry: JSONValue, today: Int, weekStart: Int) -> Double {
        let total = entry[1].double, oneOff = entry[2].double + min(0, entry[1].double - entry[2].double)
        let spread = total - oneOff
        let landed = min(7, max(0, today - weekStart + 1))
        return spread - jsRound(spread * Double(landed) / 7)
    }
}
