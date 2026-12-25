import Foundation
import GameCore
import Countries
import Finance
import Businesses

public enum Awards {
    public static let categories: [(id: String, name: String)] = [
        ("boty", "Business of the year"), ("emp", "Employer of the year"), ("rated", "Best rated business"),
        ("new", "Newcomer of the year"), ("grow", "Fastest growing"), ("ent", "Entrepreneur of the year")]

    public struct Result: Equatable { public var kind: String; public var won: Bool; public var company: String; public var why: String; public var other: String }
    public struct Year: Equatable { public var year: Int; public var results: [Result]; public var rank: Int?; public var netWorth: Double }

    static let sureRank = 10

    static func missedLine(rank: Int) -> String {
        let goal = "No award this year. The top \(sureRank) companies by sales are sure to win Business of the year."
        return rank < 1_000_000 ? goal + " Your best place is number \(rank)." : goal
    }

    public static func name(_ kind: String) -> String { categories.first { $0.id == kind }?.name ?? kind }

    public static func years(_ s: GameState) -> [Year] {
        (s.rest["aw56"]?["years"].array ?? []).map { y in
            Year(year: y["y"].int, results: y["res"].array.map { Result(kind: $0["k"].string, won: $0["me"].bool, company: $0["co"].string, why: $0["why"].string, other: $0["other"].string) },
                 rank: y["rank"].isNull ? nil : y["rank"].int, netWorth: y["nw"].double)
        }
    }
    public static func wonCount(_ s: GameState, kind: String? = nil) -> Int {
        (s.rest["aw56"]?["won"].array ?? []).filter { kind == nil || $0["k"].string == kind }.count
    }

    static func monthlyRevenue(_ co: Company) -> Double { co.lastWeekRevenue }

    static func yearly(_ s: inout GameState, data: GameData, context fc: FinanceContext) {
        guard GameCalendar.isYearEnd(week: s.week) else { return }
        let live = s.companies.filter { $0.status == .open }
        guard live.contains(where: { s.week - $0.foundedWeek >= 26 }) else { return }
        let year = GameCalendar.year(week: s.week)
        var aw = s.rest["aw56"] ?? .object(["won": .array([]), "years": .array([])])
        if aw["years"].array.contains(where: { $0["y"].int == year }) { return }
        let cur = fc.homeCurrency(s), country = fc.homeCountry(s)
        let nw = Valuation.netWorth(s, trades: data.catalog).total
        let rk = CompanyRanking.yourRank(s, data: data, scope: .country, metric: .revenue)?.rank ?? 1_000_000
        let growRank = CompanyRanking.yourRank(s, data: data, scope: .country, metric: .growth)?.rank ?? 1_000_000
        func otherName() -> String {
            let f = country.firstNames.isEmpty ? ["A"] : country.firstNames, l = country.lastNames.isEmpty ? ["Rival"] : country.lastNames
            return s.random.pick(f) + " " + s.random.pick(l) + " & Co"
        }
        var res: [JSONValue] = []
        func add(_ k: String, _ co: String, _ why: String, _ p: Double) {
            res.append(.object(["k": .string(k), "me": .bool(s.random.chance(p)), "co": .string(co), "why": .string(why), "other": .string(otherName())]))
        }
        if let best = live.max(by: { $0.lastWeekRevenue < $1.lastWeekRevenue }) {
            add("boty", best.name, "one of the biggest in the country", rk <= sureRank ? 1 : rk <= 50 ? 0.25 : rk <= 300 ? 0.05 : 0)
            if let big = live.filter({ s.staff(of: $0).count >= 15 }).max(by: { ($0.value("mood").isNull ? 60 : $0.num("mood")) < ($1.value("mood").isNull ? 60 : $1.num("mood")) }) {
                let m = big.value("mood").isNull ? 60 : big.num("mood")
                add("emp", big.name, "staff who stay and like their work", clamp((m - 62) / 40, 0, 0.6))
            }
            if let top = live.filter({ $0.lastWeekUnits > 0 && s.week - $0.foundedWeek >= 26 }).max(by: { $0.reputation < $1.reputation }) {
                add("rated", top.name, "known for good work", clamp((top.reputation - 70) / 40, 0, 0.7))
            }
            if let fresh = live.filter({ s.week - $0.foundedWeek < 60 }).max(by: { $0.lastWeekRevenue < $1.lastWeekRevenue }) {
                add("new", fresh.name, "\(cur.amount(fresh.lastWeekRevenue * 52)) a year in its first year", clamp(fresh.lastWeekRevenue * 52 / cur.scaledPrice(20e6), 0, 0.5))
            }
        }
        if let best = live.max(by: { $0.lastWeekRevenue < $1.lastWeekRevenue }) {
            add("grow", best.name, "grew faster than almost anyone", growRank <= sureRank ? 1 : growRank <= 20 ? 0.45 : growRank <= 100 ? 0.12 : 0)
        }
        let prev = aw["years"].array.last?["nw"].double ?? s.openingCash
        let g = prev > 0 ? nw / prev - 1 : 0
        if nw >= cur.scaledPrice(50e6) { add("ent", s.player.name, "net worth up \(Figures.percent(g, decimals: 0)) this year", clamp((g - 0.3) * 0.8, 0, 0.6)) }
        var years = aw["years"].array
        years.append(.object(["y": .number(Double(year)), "res": .array(res), "rank": .null, "nw": .number(nw)]))
        if years.count > 30 { years.removeFirst() }
        aw["years"] = .array(years)
        var won = aw["won"].array
        for r in res where r["me"].bool {
            won.append(.object(["y": .number(Double(year)), "k": r["k"], "co": r["co"]]))
            s.news("\(r["co"].string) wins \(name(r["k"].string).lowercased()) at the \(year) business awards.", tone: "good")
        }
        aw["won"] = .array(won)
        s.rest["aw56"] = aw
        let n = res.filter { $0["me"].bool }.count
        s.addMessage(from: "Business awards", title: "Business awards \(year)", body: n > 0 ? "You took home \(n) \(n == 1 ? "award" : "awards")." : missedLine(rank: rk), tone: n > 0 ? "good" : "n")
    }

    public static func weekly(_ s: inout GameState, data: GameData, context fc: FinanceContext) {
        CompanySale.weekly(&s, context: fc)
        yearly(&s, data: data, context: fc)
        Trophies.check(&s, data: data, context: fc)
    }
}
