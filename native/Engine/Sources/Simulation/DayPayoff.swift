import Foundation
import GameCore
import Countries
import Businesses

public struct DayWhy: Equatable, Sendable {
    public var text: String
    public var companyID: Int?
    public var section: String?
    public var amount: Double?
}

public struct DayWin: Equatable, Sendable {
    public var text: String
    public var companyID: Int
    public var section: String
    public var amount: Double
}

public enum PayoffChoice: String, Sendable, CaseIterable {
    case price, hire, campaign, supplier, item

    var title: String {
        switch self {
        case .price: return "Your price change"
        case .hire: return "Your new hire"
        case .campaign: return "Your campaign"
        case .supplier: return "Your new supplier"
        case .item: return "Your new item"
        }
    }

    var own: Set<DayCauseGroup> {
        switch self {
        case .price: return [.price]
        case .hire: return [.capacity]
        case .campaign: return [.marketing]
        case .supplier: return [.supplies, .stock]
        case .item: return [.price, .capacity]
        }
    }

    var section: String {
        switch self {
        case .price, .item: return "salesMarket"
        case .hire: return "staff"
        case .campaign: return "marketing"
        case .supplier: return "suppliers"
        }
    }
}

enum DayPayoff {
    static let key = "payoff"
    static let historyDays = 7
    static let totalDays = 30
    static let fewestDays = 3
    static let choiceDays = 7
    static let fewestCauseShare = 0.2
    static let standOutShare = 0.15

    static func store(_ s: GameState) -> JSONValue { s.rest[key] ?? .object([:]) }

    static func edit(_ s: inout GameState, _ body: (inout [String: JSONValue]) -> Void) {
        var v: [String: JSONValue] = store(s).object
        body(&v)
        s.rest[key] = .object(v)
    }

    static func samples(_ s: GameState, companyID: Int) -> [DaySample] {
        store(s)["h"][String(companyID)].array.map { DaySample(json: $0) }
    }

    static func today(_ s: GameState) -> Int { s.week * 7 + s.day }

    static func record(_ s: inout GameState, _ kind: PayoffChoice, companyID: Int, wage: Double = 0, cost: Double = 0, days: Int = 0) {
        let now = today(s)
        let past = samples(s, companyID: companyID)
        edit(&s) { v in
            var all = (v["c"]?.array ?? []).filter { $0["d"].int > now - 2 * choiceDays }
            let mine: (JSONValue) -> Bool = { $0["co"].int == companyID }
            if all.contains(where: { mine($0) && $0["d"].int == now && $0["k"].string == PayoffChoice.item.rawValue }) && kind == .price { return }
            if let i = all.firstIndex(where: { mine($0) && $0["k"].string == kind.rawValue && !$0["x"].bool && $0["d"].int >= now - choiceDays }) {
                if all[i]["d"].int == now {
                    var entry = all[i].object
                    entry["w"] = .number(all[i]["w"].double + wage)
                    entry["p"] = .number(all[i]["p"].double + (days > 0 ? cost / Double(days) : 0))
                    all[i] = .object(entry)
                    v["c"] = .array(all)
                }
                return
            }
            let since = all.filter(mine).map { $0["d"].int }.filter { $0 < now }.max() ?? Int.min
            let base = past.filter { $0.day > since && $0.day <= now }.suffix(historyDays)
            all.append(.object(["k": .string(kind.rawValue), "co": .number(Double(companyID)), "d": .number(Double(now)), "w": .number(wage),
                                "p": .number(days > 0 ? cost / Double(days) : 0), "b": .array(base.map(\.json))]))
            v["c"] = .array(all)
        }
    }

    struct Gain {
        var amount: Double
        var companyID: Int
        var kind: PayoffChoice
        var index: Int
        var rate: Double
    }

    static func gain(_ choice: JSONValue, all: [JSONValue], samples: [DaySample]) -> Double? {
        guard let kind = PayoffChoice(rawValue: choice["k"].string), !choice["x"].bool else { return nil }
        let companyID = choice["co"].int
        let start = choice["d"].int
        let others = all.filter { $0["co"].int == companyID && $0["k"].string != choice["k"].string }.map { $0["d"].int }
        if others.contains(start) { return nil }
        let end = min(start + choiceDays, others.filter { $0 > start }.min() ?? Int.max)
        let base = choice["b"].array.map { DaySample(json: $0) }
        let after = samples.filter { $0.day > start && $0.day <= end }
        guard base.count >= fewestDays, after.count >= fewestDays else { return nil }
        let wage = choice["w"].double / 30
        let spread = choice["p"].double
        let baseFixed = DayCauses.mean(base.map(\.fixed))
        func split(_ x: DaySample) -> (adjusted: Double, own: Double) {
            var other = 0.0
            var own = 0.0
            for c in DayCauses.contributions(x, normal: base) {
                if kind.own.contains(c.group) { own += c.amount } else { other += c.amount }
            }
            return (x.made - other, own)
        }
        let before = base.map { split($0).adjusted }
        let usual = DayCauses.mean(before)
        let recent = after.suffix(fewestDays).map { x -> (gain: Double, own: Double) in
            let parts = split(x)
            let unpaid = max(0, wage - (x.fixed - baseFixed))
            return (parts.adjusted - usual - unpaid - spread, parts.own)
        }
        let gain = DayCauses.mean(recent.map(\.gain))
        let own = DayCauses.mean(recent.map(\.own))
        let floor = max(DayCauses.swing(before), 0.05 * abs(usual), 1)
        guard recent.allSatisfy({ $0.gain > 0 }), gain > floor, own > 0 else { return nil }
        return min(gain, own)
    }

    static let billWords: [String: String] = [
        "wages": "wages were the biggest bill", "rent": "rent was the biggest bill", "supplies": "supplies were the biggest bill",
        "marketing": "marketing was the biggest bill", "equipment": "equipment wear was the biggest cost",
        "insurance": "insurance was the biggest bill", "interest": "loan interest was the biggest bill",
        "other": "running costs were the biggest bill", "oneoff": "one-off payments were the biggest bill",
        "fines": "fines were the biggest bill", "losses": "refunds and losses were the biggest cost"
    ]

    static func biggestBill(_ report: DayReport) -> String? {
        report.resultLines.filter { $0.amount < 0 && $0.id != "revenue" }.min { $0.amount < $1.amount }.flatMap { billWords[$0.id] }
    }

    static func lossWhy(_ report: DayReport, cause: String? = nil) -> String {
        let bill = biggestBill(report)
        if let cause {
            return "You lost money because \(cause)." + (bill.map { " " + $0.prefix(1).uppercased() + String($0.dropFirst()) + "." } ?? "")
        }
        return bill.map { "You lost money: \($0)." } ?? "You lost money today."
    }

    static func standsOut(_ change: Double, history: [Double]) -> Bool {
        abs(change) > max(DayCauses.swing(history), standOutShare * abs(DayCauses.mean(history)), 1)
    }
}

public extension GameEngine {
    mutating func dayPayoff(report: inout DayReport) {
        let now = DayPayoff.today(state)
        let home = homeCurrency
        let data = self.data
        var rows: [(co: Company, sample: DaySample, past: [DaySample], rate: Double)] = []
        let visit = DayLoop.result(state).flatMap { $0.week * 7 + $0.day >= now - 1 ? $0 : nil }
        for co in state.companies where co.status.isLive {
            guard let facts = state.transient.dayFacts[co.id] else { continue }
            let past = DayPayoff.samples(state, companyID: co.id).filter { $0.day < now && $0.day > now - 1 - DayPayoff.historyDays }
            var x = DaySample()
            x.day = now
            x.made = facts.made
            x.fixed = facts.fixed
            x.extra = (facts.booked["fine"] ?? 0) + (facts.booked["loss"] ?? 0)
            x.trace = facts.trace
            for e in visit?.effects ?? [] where e.companyID == co.id && e.money != 0 {
                x.move = e.money
                x.moveName = e.move
            }
            if let v = visit?.visit, v.companyID == co.id {
                x.visit = v.money
                x.visitName = v.kind.title
            }
            let staff = state.staff(of: co)
            x.staff = staff.map(\.id).sorted()
            if let before = past.last {
                if let fresh = staff.first(where: { !before.staff.contains($0.id) }) { x.newStaff = (data.catalog.tables.roles[fresh.role]?.name ?? fresh.role).lowercased() }
                if x.newStaff.isEmpty, past.dropLast().count > 0, let earlier = past.first, staff.contains(where: { !earlier.staff.contains($0.id) }) { x.newStaff = before.newStaff }
            }
            x.sick = staff.filter { ($0.sickUntilWeek ?? 0) > state.week }.map { state.people[$0.id]?.name ?? "Someone" }
            let cur = currency(for: co)
            rows.append((co, x, past, cur.rate / max(home.rate, 0.000001)))
        }
        let totals = DayPayoff.store(state)["t"].array.filter { $0["d"].int < now && $0["d"].int > now - DayPayoff.totalDays }
        report.why = why(report: report, rows: rows, totals: totals.map { (day: $0["d"].int, profit: $0["p"].double) }, home: home)
        if let loss = lossReason(report, found: report.why, home: home) { report.why = loss }
        let choices = DayPayoff.store(state)["c"].array
        var won: [DayPayoff.Gain] = []
        for (i, c) in choices.enumerated() {
            guard let row = rows.first(where: { $0.co.id == c["co"].int }), let kind = PayoffChoice(rawValue: c["k"].string),
                  let amount = DayPayoff.gain(c, all: choices, samples: row.past + [row.sample]) else { continue }
            won.append(DayPayoff.Gain(amount: amount * row.rate, companyID: row.co.id, kind: kind, index: i, rate: row.rate))
        }
        let best = won.max { $0.amount < $1.amount }
        if let best {
            report.win = DayWin(text: "\(best.kind.title) paid off: \(home.change(best.amount)) a day.", companyID: best.companyID,
                                section: best.kind.section, amount: best.amount)
        }
        let profit = report.profit
        update { s, _, _ in DayPayoff.edit(&s) { v in
            var history = v["h"]?.object ?? [:]
            for row in rows {
                history[String(row.co.id)] = .array((row.past + [row.sample]).suffix(DayPayoff.historyDays).map(\.json))
            }
            v["h"] = .object(history)
            v["t"] = .array(totals + [.object(["d": .number(Double(now)), "p": .number(profit)])])
            if let best, var all = v["c"]?.array, best.index < all.count {
                var entry = all[best.index].object
                entry["x"] = .bool(true)
                all[best.index] = .object(entry)
                v["c"] = .array(all)
            }
        } }
    }

    private func lossReason(_ report: DayReport, found: DayWhy?, home: Currency) -> DayWhy? {
        guard report.profit < -0.5 else { return nil }
        if let found, let amount = found.amount, amount < 0 { return nil }
        let costs = report.resultLines.filter { $0.amount < 0 }
        guard let biggest = costs.min(by: { $0.amount < $1.amount }) else { return nil }
        let cameIn = report.resultLines.filter { $0.amount > 0 }.reduce(0) { $0 + $1.amount }
        let wentOut = -costs.reduce(0) { $0 + $1.amount }
        let named = biggest.label.prefix(1).lowercased() + biggest.label.dropFirst()
        let text = "A loss today: \(home.change(report.profit)), because \(home.amount(wentOut)) went out and only \(home.amount(cameIn)) came in; "
            + "the biggest cost was \(named) at \(home.amount(-biggest.amount))."
        return DayWhy(text: text, companyID: found?.companyID, section: found?.section)
    }

    private func why(report: DayReport, rows: [(co: Company, sample: DaySample, past: [DaySample], rate: Double)],
                     totals: [(day: Int, profit: Double)], home: Currency) -> DayWhy? {
        let history = totals.suffix(DayPayoff.historyDays).map(\.profit)
        let loss = report.profit < -0.5
        let plain: DayWhy? = loss ? DayWhy(text: DayPayoff.lossWhy(report)) : nil
        guard history.count >= DayPayoff.fewestDays else { return plain }
        let change = report.profit - DayCauses.mean(history)
        guard DayPayoff.standsOut(change, history: history) else { return plain ?? DayWhy(text: "A normal day.") }
        let best = totals.count >= DayPayoff.historyDays && totals.allSatisfy { report.profit > $0.profit }
        let mood = best ? "Best day this month" : change > 0 ? "A good day" : "Slow day"
        let moved = rows.compactMap { row -> (id: Int, name: String, sample: DaySample, past: [DaySample], change: Double, rate: Double)? in
            guard row.past.count >= DayPayoff.fewestDays else { return nil }
            let made = row.past.map(\.made)
            let delta = row.sample.made - DayCauses.mean(made)
            guard delta * change > 0, DayPayoff.standsOut(delta, history: made) else { return nil }
            return (row.co.id, row.co.name, row.sample, row.past, delta, row.rate)
        }.max { abs($0.change * $0.rate) < abs($1.change * $1.rate) }
        if loss && change > 0 { return plain }
        guard let moved else { return plain ?? DayWhy(text: "\(mood).") }
        let found = DayCauses.contributions(moved.sample, normal: moved.past)
            .filter { $0.amount * moved.change > 0 && abs($0.amount) >= DayPayoff.fewestCauseShare * abs(moved.change) }
            .max { abs($0.amount) < abs($1.amount) }
        guard let found else { return DayWhy(text: plain?.text ?? "\(mood).", companyID: moved.id, section: "results") }
        let amount = found.amount * moved.rate
        let words = DayWords.cause(found.group, up: found.amount > 0, today: moved.sample, normal: moved.past,
                                   weekday: GameCalendar.date(week: state.week, dayOffset: state.day).weekday)
        let place = rows.count > 1 ? " That was at \(moved.name)." : ""
        let said = loss ? DayPayoff.lossWhy(report, cause: words) : "\(mood), because \(words)."
        return DayWhy(text: said + place, companyID: moved.id,
                      section: found.group.section, amount: amount)
    }
}
