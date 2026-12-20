import Foundation
import GameCore
import Countries
import Finance

public enum PrivateDeals {
    public static let action = "pvo"
    public static let cooldownWeeks = 6
    public static let maxWaiting = 2
    public static let askPremium = 0.15
    public static let counterPremium = 0.07
    public static let acceptRoomUtilization = 0.85
    public static let shortfallLimit = 0.85
    public static let lateReputationCost = 1.0

    public struct Booking: Equatable, Sendable {
        public var customer: String
        public var units: Double
        public var week: Int
        public var premium: Double
    }

    static func ways(_ co: Company, data: GameData) -> [Balance.SalesWay] {
        (data.balance.salesWays[co.type] ?? []).filter { $0.kind == "offer" }
    }

    public static func eligible(_ co: Company, data: GameData) -> Bool {
        co.status == .open && co.chosenChannel != .business && !ways(co, data: data).isEmpty && co.lastWeek.capacity >= 1
    }

    public static func chance(_ co: Company) -> Double {
        0.12 * (0.6 + (co.awareness == 0 ? 20 : co.awareness) / 60) * (0.5 + VolumeContracts.ratingFactor(co))
    }

    public static func bookings(_ co: Company, from week: Int) -> [Booking] {
        VolumeContracts.store(co)["one"].array.filter { $0["w"].int >= week }
            .map { Booking(customer: $0["who"].string, units: $0["u"].double, week: $0["w"].int, premium: $0["pm"].double) }
    }

    static func book(_ s: inout GameState, companyID: Int, customer: String, units: Double, week: Int, premium: Double) {
        guard let i = s.companyIndex(companyID) else { return }
        var sw = VolumeContracts.store(s.companies[i])
        var one = sw["one"].array
        one.append(.object(["w": .number(Double(week)), "u": .number(units), "who": .string(customer), "pm": .number(premium)]))
        sw["one"] = .array(one)
        VolumeContracts.addLog(&sw, week: s.week, "Took an order from \(customer).")
        s.companies[i].set(CompanyKey.salesWays, sw)
    }

    static func weekly(_ s: inout GameState, _ i: Int, _ bd: Trade, data: GameData) {
        settle(&s, i, bd, data: data)
        offer(&s, i, bd, data: data)
    }

    static func offer(_ s: inout GameState, _ i: Int, _ bd: Trade, data: GameData) {
        let co = s.companies[i]
        guard eligible(co, data: data) else { return }
        var sw = VolumeContracts.store(co)
        if !sw["lastP"].isNull && s.week - sw["lastP"].int < cooldownWeeks { return }
        let waiting = s.messages.filter { $0.status == "open" && $0.companyID == co.id && $0.actionID == action }.count
        guard waiting < maxWaiting else { return }
        var h = HashedRandom("\(s.seed):pvo:\(s.week):\(co.id)")
        guard h.next() < chance(co) else { return }
        let kinds = ways(co, data: data)
        let way = kinds[min(kinds.count - 1, Int(h.next() * Double(kinds.count)))]
        sw["lastP"] = .number(Double(s.week))
        s.companies[i].set(CompanyKey.salesWays, sw)
        let w = World(state: s, data: data)
        let dc = max(0.3, bd.normalDemand * (w.city(co)?.demand ?? 1))
        let lw = co.lastWeek
        let real = max(0.5, min(dc, max(lw.demand, lw.units, dc * 0.15)))
        let units = max(1, jsRound(real * (0.1 + 0.2 * h.next())))
        let when = s.week + 3 + Int(h.next() * 3)
        let buyer = Personas.customer("pvo:\(s.seed):\(s.week):\(co.id)", country: w.country(co), trade: "Customer")
        let who = buyer.company
        let tk = Pricing.ticket(co, bd, w)
        if let manager = co.managerID.flatMap({ s.people[$0]?.name }) {
            if lw.utilization < acceptRoomUtilization {
                book(&s, companyID: co.id, customer: who, units: units, week: when, premium: 0)
                s.note("\(manager) took \(way.name.lowercased()) from \(who) for \(co.name).", tone: "good", companyID: co.id)
            } else {
                s.note("\(manager) turned down \(way.name.lowercased()) from \(who): no room.", tone: "n", companyID: co.id)
            }
            return
        }
        announce(&s, company: co, who: who, wayName: way.name, units: units, when: when, worth: units * tk, data: data)
    }

    @discardableResult
    public static func announce(_ s: inout GameState, company co: Company, who: String, wayName: String, units: Double, when: Int, worth: Double, data: GameData) -> Int {
        let cur = World(state: s, data: data).currency(co)
        return s.addMessage(kind: "ask", from: who, title: "\(who) asks about \(wayName.lowercased())",
                     body: "\(Int(units)) \u{00B7} deliver week \(when) \u{00B7} \(cur.amount(worth))",
                     companyID: co.id, tone: "n", status: "open",
                     options: [.option("Accept", "Take the order at your price."),
                               .option("Ask for more", "Ask \(Figures.percent(askPremium, decimals: 0)) more, about \(cur.amount(worth * (1 + askPremium))). They counter halfway."),
                               .option("Decline")],
                     action: action,
                     data: .object(["who": .string(who), "u": .number(units), "when": .number(Double(when)), "way": .string(wayName), "worth": .number(worth)]),
                     expiresWeek: s.week + 2, route: .decision)
    }

    public static func answer(_ s: inout GameState, message m: Message, option: Int, data: GameData) {
        let isCounter = m.value("data")["counter"].bool
        guard option < (isCounter ? 1 : 2), let i = s.companyIndex(m.companyID), s.companies[i].status == .open else { return }
        let d = m.value("data")
        let who = d["who"].string, when = d["when"].int, units = d["u"].double
        guard when > s.week else {
            s.note("\(who) went elsewhere: the answer came too late.", tone: "n", companyID: m.companyID)
            return
        }
        if isCounter {
            book(&s, companyID: m.companyID, customer: who, units: units, week: when, premium: counterPremium)
            return
        }
        if option == 0 {
            book(&s, companyID: m.companyID, customer: who, units: units, week: when, premium: 0)
            return
        }
        let co = s.companies[i]
        let cur = World(state: s, data: data).currency(co)
        let base = d["worth"].double
        let asked = cur.amount(base * (1 + counterPremium))
        s.addMessage(kind: "ask", from: who, title: "\(who) counters at \(Figures.percent(counterPremium, decimals: 0)) more",
                     body: "\(Figures.percentChange(counterPremium, decimals: 0)): \(asked) instead of \(cur.amount(base))",
                     companyID: co.id, tone: "n", status: "open",
                     options: [.option("Accept", "Take the order at the counter-offer."), .option("Decline", "Turn the order down.")],
                     action: action, data: .object(["who": .string(who), "u": .number(units), "when": .number(Double(when)), "worth": .number(base), "counter": true]),
                     expiresWeek: s.week + 2, route: .decision)
    }

    static func settle(_ s: inout GameState, _ i: Int, _ bd: Trade, data: GameData) {
        var sw = VolumeContracts.store(s.companies[i])
        let all = sw["one"].array
        guard !all.isEmpty else { return }
        let due = all.filter { $0["w"].int == s.week }
        sw["one"] = .array(all.filter { $0["w"].int > s.week })
        s.companies[i].set(CompanyKey.salesWays, sw)
        guard !due.isEmpty else { return }
        let co = s.companies[i]
        let lw = co.lastWeek
        let served = lw.demand > 0 ? min(1, lw.units / lw.demand) : 1
        let w = World(state: s, data: data)
        let tk = Pricing.ticket(co, bd, w)
        for o in due {
            let who = o["who"].string
            if served < shortfallLimit {
                s.companies[i].reputation = max(0, s.companies[i].reputation - lateReputationCost)
                s.addMessage(from: who, title: "Order late: \(who)", body: "\(co.name) could not fill the order in time. The name suffers.", companyID: co.id, tone: "bad")
                continue
            }
            let premium = o["pm"].double
            if premium > 0 {
                Payments.companyReceives(&s, companyID: co.id, amount: o["u"].double * tk * premium, category: "rev", label: "Extra paid by \(who)")
            }
            s.note("\(who)'s order was delivered.", tone: "good", companyID: co.id)
        }
    }
}
