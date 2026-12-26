import Foundation
import GameCore
import Countries
import Finance

public enum CashWatch {
    public static let kind = "cash"
    public static let title = "Your cash is running low"
    public static let window = 8
    public static let minimumWeeks = 4
    public static let warnBelowWeeks = 4.0
    public static let recoveredAtWeeks = 8.0
    public static let repeatAfterWeeks = 4
    public static let worseShare = 0.5
    public static let oneOffFactor = 2.0
    static let storeKey = "cashwatch"
    static let costKeys = ["cogs", "wages", "rent", "mkt", "ins", "acc"]
    static let incomeLines = ["Rent received", "Estates", "Charter and rent"]
    static let costLines = ["Rent paid", "Machine lease:", "Main office and its staff", "Expenses: "]

    public struct Outlook: Equatable, Sendable {
        public var cash: Double
        public var taxDue: Double
        public var weeklyGap: Double
        public var weeklyLoans: Double
        public var results: [Int: Double]
        public var available: Double { max(0, cash - taxDue) }
        public var weeksLeft: Double { weeklyGap > 0 ? available / weeklyGap : .infinity }
        public var worst: Int? { results.filter { $0.value < 0 }.sorted { $0.value != $1.value ? $0.value < $1.value : $0.key < $1.key }.first?.key }
    }

    static func record(_ s: inout GameState) {
        var store = s.rest[storeKey] ?? .object([:])
        let before = store["tot"].object
        let since = store["at"].int
        let started = !store["at"].isNull
        var totals: [String: JSONValue] = [:]
        var businesses: [String: JSONValue] = [:]
        for co in s.companies where co.status != .sold && co.status != .bust {
            let now = co.activity.total
            let key = String(co.id)
            totals[key] = .object(now.mapValues { .number($0) })
            guard let was = before[key] else { continue }
            func change(_ category: String) -> Double { (now[category] ?? 0) - was[category].double }
            businesses[key] = .object(["i": .number(change("rev")), "c": .number(costKeys.reduce(0) { $0 + change($1) }), "o": .number(change("oth"))])
        }
        var other = 0.0
        for line in s.statement where !line.isBusinessFlow && line.week * 7 + line.day > since {
            if incomeLines.contains(where: { line.label.hasPrefix($0) }) || costLines.contains(where: { line.label.hasPrefix($0) }) { other += line.amount }
        }
        store["tot"] = .object(totals)
        store["at"] = .number(Double(s.week * 7 + s.day))
        if started {
            var weeks = store["w"].array
            weeks.append(.object(["b": .object(businesses), "p": .number(other)]))
            store["w"] = .array(Array(weeks.suffix(window)))
        }
        s.rest[storeKey] = store
    }

    static func lostLastWeek(_ s: GameState, _ companyID: Int) -> Bool {
        guard let row = s.rest[storeKey]?["w"].array.last?["b"][String(companyID)], !row.isNull else { return false }
        return row["i"].double - row["c"].double - row["o"].double < 0
    }

    static func median(_ values: [Double]) -> Double {
        let sorted = values.sorted()
        guard !sorted.isEmpty else { return 0 }
        let mid = sorted.count / 2
        return sorted.count % 2 == 1 ? sorted[mid] : (sorted[mid - 1] + sorted[mid]) / 2
    }

    static func capped(_ oneOffs: [Double]) -> [Double] {
        let limit = median(oneOffs) * oneOffFactor
        return oneOffs.map { min($0, limit) }
    }

    static func weeklyResults(_ rows: [JSONValue]) -> [BusinessHealth.Period] {
        zip(rows, capped(rows.map { $0["o"].double })).map { row, other in
            BusinessHealth.Period(sales: row["i"].double, result: row["i"].double - row["c"].double - other)
        }
    }

    static func monthlyResults(_ months: [ActivityMonth]) -> [BusinessHealth.Period] {
        let others = months.map { $0.categories["oth"] ?? 0 }
        return zip(months, zip(others, capped(others))).map { month, other in
            BusinessHealth.Period(sales: month.revenue, result: month.profit + other.0 - other.1)
        }
    }

    static func rows(_ weeks: [JSONValue], _ companyID: Int) -> [JSONValue] {
        weeks.map { $0["b"][String(companyID)] }.filter { !$0.isNull }
    }

    public static func recentResults(_ s: GameState, company co: Company) -> [BusinessHealth.Period] {
        let weekly = rows(s.rest[storeKey]?["w"].array ?? [], co.id)
        if weekly.count >= minimumWeeks || co.activityHistory.isEmpty { return weeklyResults(weekly) }
        return monthlyResults(Array(co.activityHistory.suffix(6)))
    }

    public static func yearResults(_ co: Company) -> [BusinessHealth.Period] {
        monthlyResults(Array(co.activityHistory.suffix(12)))
    }

    public static func outlook(_ s: GameState, data: GameData) -> Outlook? {
        let weeks = s.rest[storeKey]?["w"].array ?? []
        guard weeks.count >= minimumWeeks else { return nil }
        var results: [Int: Double] = [:]
        for co in s.companies where co.status != .sold && co.status != .bust {
            let own = weeklyResults(rows(weeks, co.id))
            guard own.count >= minimumWeeks else { continue }
            results[co.id] = own.reduce(0) { $0 + $1.result } / Double(own.count)
        }
        let other = weeks.reduce(0) { $0 + $1["p"].double } / Double(weeks.count)
        let context = FinanceContext(countries: data.countries, trades: data.catalog)
        let loans = s.loans.filter { $0.balance > 1 }.reduce(0) { $0 + Banking.instalment(of: $1, state: s, context: context).total } * 12 / 52
        let income = results.values.reduce(0, +) + other
        return Outlook(cash: s.cash, taxDue: TaxBills.owed(s), weeklyGap: loans - income, weeklyLoans: loans, results: results)
    }

    static func isWarning(_ m: Message) -> Bool { m.actionID == "emg37" && m.value("data")["kind"].string == kind }

    public static func weekly(_ s: inout GameState, data: GameData) {
        record(&s)
        guard let o = outlook(s, data: data) else { return }
        var store = s.rest[storeKey] ?? .object([:])
        if o.weeklyGap <= 0 || o.weeksLeft >= recoveredAtWeeks {
            store["warn"] = .null
            s.rest[storeKey] = store
            return
        }
        guard s.cash > 0, o.weeksLeft < warnBelowWeeks else { return }
        if s.messages.contains(where: { isWarning($0) && $0.status == "open" }) { return }
        let last = store["warn"]
        if !last.isNull && (s.week - last["w"].int < repeatAfterWeeks || o.available >= last["c"].double * worseShare) { return }
        store["warn"] = .object(["w": .number(Double(s.week)), "c": .number(o.available)])
        s.rest[storeKey] = store
        let content = content(s, o, data: data)
        s.postEvent(kind: "ask", from: "Your bank", title: title, body: content.body, tone: "bad", status: "open",
                    options: content.options, action: "emg37", data: content.data, expiresWeek: s.week + 2)
    }

    struct Content { var body: String; var options: [JSONValue]; var data: JSONValue }

    static func marketingSpend(_ co: Company, week: Int) -> Double {
        let paused = co.value(CompanyKey.flags)["mktPausedWeek"]
        if !paused.isNull && week - paused.int <= 1 { return 0 }
        return co.value(CompanyKey.marketing).object.values.reduce(0) { $0 + $1["b"].double }
    }

    static func content(_ s: GameState, _ o: Outlook?, data: GameData) -> Content {
        let cur = ManagerModel.playerCurrency(s, data)
        func money(_ v: Double) -> String { cur.amount(jsRound(v)) }
        let losing: [Company] = s.companies.filter { co in
            guard co.status == .open else { return false }
            if let o { return (o.results[co.id] ?? 0) < 0 }
            return co.activity.estimatedProfit(.month) < 0
        }
        let advertising = losing.filter { marketingSpend($0, week: s.week) > 0 }
        let saving = advertising.reduce(0) { $0 + marketingSpend($1, week: s.week) }
        var lines = ["You have \(money(s.cash))."]
        var lasts = ""
        var gap = 0.0
        if let o, o.weeklyGap > 0 {
            gap = o.weeklyGap
            if o.taxDue > s.cash { lines.append("You owe \(money(o.taxDue)) in tax, more than you have.") }
            else if o.taxDue > 0 { lines.append("\(money(o.taxDue)) of it is owed in tax.") }
            lines.append("Running costs are about \(money(gap)) a week more than your income.")
            let whole = Int(saturating: o.weeksLeft.rounded(.down))
            lasts = whole < 1 ? "less than a week" : "about \(whole) week\(whole == 1 ? "" : "s")"
            lines.append("At this rate your cash lasts \(lasts).")
            if let id = o.worst, let co = s.company(id) { lines.append("\(co.name) loses the most: about \(money(-(o.results[id] ?? 0))) a week.") }
            else if o.weeklyLoans > 0 { lines.append("No business is losing money. Loan payments are about \(money(o.weeklyLoans)) a week.") }
        }
        var options: [JSONValue] = []
        var codes: [String] = []
        if saving > 0 {
            options.append(.option("Stop marketing where money is lost", "Saves about \(money(saving)) a week at \(advertising.map { $0.name }.joined(separator: ", "))."))
            codes.append("mktcut")
        }
        options.append(.option("Borrow from the bank", gap > 0 ? "Opens Bank loans. 12 weeks of the gap is about \(money(gap * 12))." : "Opens Bank loans."))
        codes.append("borrow")
        options.append(.option("Wait and watch", lasts.isEmpty ? "Nothing changes." : "Nothing changes. Your cash lasts \(lasts)."))
        codes.append("wait")
        let info: JSONValue = .object(["kind": .string(kind), "codes": .array(codes.map { .string($0) }),
                                       "ids": .array(advertising.map { .number(Double($0.id)) }), "save": .number(saving)])
        return Content(body: lines.joined(separator: "\n"), options: options, data: info)
    }

    public static func code(of m: Message, option idx: Int) -> String? {
        guard isWarning(m) else { return nil }
        let codes = m.value("data")["codes"].array
        return codes.indices.contains(idx) ? codes[idx].string : nil
    }

    static func answer(_ s: inout GameState, message m: Message, option idx: Int) {
        guard code(of: m, option: idx) == "mktcut" else { return }
        for id in m.value("data")["ids"].array {
            if let i = s.companyIndex(id.int) { s.companies[i].set(CompanyKey.marketing, .object([:])) }
        }
    }

    static func outcome(_ s: GameState, message m: Message, option idx: Int, data: GameData) -> String? {
        switch code(of: m, option: idx) {
        case "mktcut":
            let names = m.value("data")["ids"].array.compactMap { s.company($0.int)?.name }.joined(separator: ", ")
            return "Marketing stopped at \(names). Saves about \(ManagerModel.playerCurrency(s, data).amount(jsRound(m.value("data")["save"].double))) a week."
        case "borrow": return "Choose a loan in the Bank."
        case "wait": return "Nothing changed."
        default: return nil
        }
    }

    public static func adopt(_ s: inout GameState, data: GameData) {
        let old = s.messages.filter { isWarning($0) && $0.status == "open" && $0.value("data")["codes"].isNull }
        guard let newest = old.map({ $0.id }).max() else { return }
        let current = s.messages.contains { isWarning($0) && $0.status == "open" && !$0.value("data")["codes"].isNull }
        let dropped = Set(old.map { $0.id }.filter { current || $0 != newest })
        s.messages.removeAll { dropped.contains($0.id) }
        for id in dropped { s.dequeueEvent(id) }
        guard !current, let k = s.messages.firstIndex(where: { $0.id == newest }) else { return }
        let content = content(s, outlook(s, data: data), data: data)
        var m = s.messages[k]
        m.from = "Your bank"; m.title = title; m.body = content.body; m.companyID = 0
        m.set("opts", .array(content.options))
        m.set("data", content.data)
        s.messages[k] = m
    }
}
