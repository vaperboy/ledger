import Foundation
import GameCore
import Countries
import Finance
import Businesses

public extension Trophies {
    struct Progress: Equatable, Sendable {
        public enum Unit: Sendable { case count, money, percent, years }
        public var need: String
        public var now: Double
        public var target: Double
        public var unit: Unit
        public var measured: Bool { target > 0 }
        public var fraction: Double { target > 0 ? min(1, max(0, now / target)) : 0 }
    }

    static func progress(_ s: GameState, data: GameData, context fc: FinanceContext) -> [String: Progress] {
        let f = Facts(s: s, data: data, cur: fc.homeCurrency(s), netWorth: Valuation.netWorth(s, trades: data.catalog, forGoals: true),
                      live: s.companies.filter { $0.status == .open || $0.status == .closed }, ever: s.companies)
        let have: Set<String> = Set(entries(s).filter { $0.reachedWeek != nil }.map(\.id))
        var out: [String: Progress] = [:]
        for t in all where !have.contains(t.id) {
            if let p = step(t, f) { out[t.id] = p }
        }
        return out
    }

    private static func step(_ t: Trophy, _ f: Facts) -> Progress? {
        func words(_ need: String) -> Progress { Progress(need: need, now: 0, target: 0, unit: .count) }
        func count(_ need: String, _ now: Int, _ target: Double) -> Progress { Progress(need: need, now: Double(now), target: target, unit: .count) }
        func money(_ need: (String) -> String, _ now: Double, _ mark: Double) -> Progress {
            let target: Double = f.named(mark)
            return Progress(need: need(f.cur.amount(target)), now: now, target: target, unit: .money)
        }
        let v: Double = t.rung
        let n: Int = Int(v)
        switch t.ladder {
        case "bv": return count("Reach a brand value of \(n) and make money three months running", Int(BrandValues.group(f.s).score), v)
        case "nw": return money({ "Be worth \($0)" }, f.nw, v)
        case "dv": return money({ "Get \($0) paid out by your companies" }, f.s.stats.dividendsReceived, v)
        case "tx": return money({ "Pay \($0) in tax" }, f.s.stats.taxPaid, v)
        case "pf": return money({ "Own shares, funds and coins worth \($0)" }, f.portfolio, v)
        case "jb": return count("Give \(n) people work", f.jobs, v)
        case "mg": return count("Have \(n) managers", f.managers, v)
        case "co": return count("Run \(n) companies at once", f.open, v)
        case "ty": return count("Run \(n) kinds of business", f.types, v)
        case "cc": return count("Work in \(n) countries", f.countries, v)
        case "yr": return Progress(need: "Stay in business for \(n) years", now: max(0, f.years), target: v, unit: .years)
        case "aw": return count(n == 1 ? "Win a business award" : "Win \(n) business awards", Awards.wonCount(f.s), v)
        case "n1": return count("Sell the most in \(n) markets", Ambitions.marketsLed(f.s, f.data).count, v)
        case "rk": return words(n == 1 ? "Sell more than every company in your country" : "Be one of the \(n) biggest in your country")
        case "ch": return count("Have \(n) places in one business", TrophiesMore.mostLocations(f.s), v)
        case "fr": return count(n == 1 ? "Get a franchise partner" : "Have \(n) franchise places", TrophiesMore.franchiseUnits(f), v)
        default: break
        }
        switch t.id {
        case "cust": return words("Sell to 10 customers a week, a month after opening")
        case "emp": return words("Pay a worker and still make money")
        case "profit": return words("Make money for a whole month")
        case "year": return words("Stay open a year and make money")
        case "mgr": return words("A manager makes money three months running")
        case "branch": return words("Make money with two of the same business")
        case "q3": return words("Make money three months running")
        case "debt0": return words("Pay off every loan")
        case "div": return words("Take your first share of profit")
        case "abroad": return words("Open a company in another country")
        case "ten": return count("Pay 10 people and still make money", f.jobs, 10)
        case "hundred": return count("Give 100 people work", f.jobs, 100)
        case "million": return money({ "Be worth \($0)" }, f.nw, 1e6)
        case "tenm": return money({ "Be worth \($0)" }, f.nw, 10e6)
        case "hm": return money({ "Be worth \($0)" }, f.nw, 100e6)
        case "bn": return money({ "Be worth \($0)" }, f.nw, 1e9)
        case "bank": return words("Run a bank")
        case "fam": return count("Own businesses in 9 kinds of trade", f.families, 9)
        case "oil": return words("Run an oil and gas company")
        case "club": return words("Own a football club")
        case "listed": return words("Put a company on the stock exchange")
        case "pe1": return words("Put money in a private equity fund")
        case "pe2": return words("Get twice your money back from a fund")
        case "boty": return words("Win business of the year")
        case "give": return words("Give something to a city")
        case "g10": return count("Give 10 gifts to cities", Giving.count(f.s), 10)
        case "stars": return words("Get 4.5 stars from 50 reviews")
        case "st48": return words("Get 4.8 stars from 500 reviews")
        case "tyall": return count("Run every kind of business", f.types, Double(f.data.catalog.order.count))
        case "ten10": return Progress(need: "Keep a worker for 10 years", now: Double(TrophiesMore.tenure(f)) / 52, target: 10, unit: .years)
        case "mgr10": return words("Keep a manager for 10 years")
        case "hq5": return count("Have 5 people at your main office", f.s.headOfficeStaff().count, 5)
        case "abr50": return Progress(need: "Get half your sales from other countries", now: Ambitions.abroadShare(f.s, f.data) * 100, target: 50, unit: .percent)
        case "lx1": return words("Buy something at Aurum")
        case "lxj": return words("Buy a jet")
        case "lxy": return words("Buy a yacht")
        case "lxe": return words("Buy an estate")
        case "lxi": return words("Buy the island")
        case "lxm": return words("Lend a work to a museum")
        case "lxw": return words("Rent out or charter something you own")
        case "lxc5": return count("Own 5 cars from Aurum", Luxury.pieces(f.s).filter { $0.item.category == "cars" }.count, 5)
        case "no1": return words("Sell more than anyone in one market")
        case "top10": return words("Be in the top 10 in your country")
        default: return t.id.hasPrefix("yg_") ? words("Reach this goal for a year on the Group page") : nil
        }
    }
}
