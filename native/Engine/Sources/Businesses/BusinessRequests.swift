import Foundation
import GameCore
import Countries
import Finance

public enum BusinessRequests {
    public static let cooldownWeeks = 8
    public static let chancePerWeek = 0.07
    public static let declineGoodwill = 0.5
    public static let talkStep = 0.06
    public static let eventPremium = 0.15
    static let maxContracts = 3
    static let roomShare = 0.6
    static let marker = "breq"

    public enum Kind: String, CaseIterable, Sendable {
        case standing, volume, event
        public var title: String { self == .standing ? "Standing order" : self == .volume ? "Bigger volume" : "Event order" }
        var discount: Double { self == .standing ? 0.05 : self == .volume ? 0.15 : 0 }
        var weeks: Int { self == .standing ? 13 : self == .volume ? 26 : 1 }
        var share: ClosedRange<Double> { self == .standing ? 0.08...0.14 : self == .volume ? 0.15...0.25 : 0.2...0.5 }
    }

    public static func eligible(_ co: Company, _ bd: Trade) -> Bool {
        co.status == .open && (KeyAccounts.allowed(co, bd) || SalesChannel.takesContracts(co)) && co.lastWeek.demand > 0 && co.lastWeek.capacity >= 1
    }

    static func waiting(_ s: GameState, _ companyID: Int) -> Bool {
        s.messages.contains { $0.status == "open" && $0.companyID == companyID && $0.actionID == VolumeContracts.action && $0.value("data")[marker].bool }
    }

    static func weekly(_ s: inout GameState, _ i: Int, _ bd: Trade, data: GameData) {
        let co = s.companies[i]
        guard eligible(co, bd), !waiting(s, co.id) else { return }
        var sw = VolumeContracts.store(co)
        if !sw["lastB"].isNull && s.week - sw["lastB"].int < cooldownWeeks { return }
        var h = HashedRandom("\(s.seed):breq:\(s.week):\(co.id)")
        guard h.next() < chancePerWeek * (0.5 + co.reputation / 100) else { return }
        let kind = Kind.allCases[min(Kind.allCases.count - 1, Int(h.next() * Double(Kind.allCases.count)))]
        let real = max(co.lastWeek.demand, co.lastWeek.units)
        let share = kind.share.lowerBound + (kind.share.upperBound - kind.share.lowerBound) * h.next()
        let units = max(1, jsRound(real * share))
        if kind != .event {
            guard sw["ct"].array.count < maxContracts, VolumeContracts.committedUnits(co) + units <= co.lastWeek.capacity * roomShare else { return }
        }
        let w = World(state: s, data: data)
        let who = Personas.customer("breq:\(s.seed):\(s.week):\(co.id)", country: w.country(co), trade: "Customer").company
        let terms = VolumeContracts.Terms(name: kind.title, customer: who, units: units, discount: kind.discount, weeks: kind.weeks,
                                          paymentWeeks: 2, reliability: jsRound((0.65 + 0.3 * h.next()) * 100) / 100)
        sw["lastB"] = .number(Double(s.week))
        s.companies[i].set(CompanyKey.salesWays, sw)
        var d = VolumeContracts.json(terms).object
        d[marker] = true
        if kind == .event {
            d["once"] = true
            d["when"] = .number(Double(s.week + 3 + Int(h.next() * 3)))
        }
        if let manager = co.managerID.flatMap({ s.people[$0]?.name }) {
            if co.lastWeek.utilization < PrivateDeals.acceptRoomUtilization {
                accept(&s, companyID: co.id, data: .object(d))
                s.note("\(manager) took the \(kind.title.lowercased()) from \(who) for \(co.name).", tone: "good", companyID: co.id)
            } else {
                s.note("\(manager) turned down the \(kind.title.lowercased()) from \(who): no room.", tone: "n", companyID: co.id)
            }
            return
        }
        post(&s, companyID: co.id, data: .object(d), title: "\(who) asks for \(article(kind))", talk: true)
    }

    static func article(_ kind: Kind) -> String { kind == .standing ? "a standing order" : kind == .volume ? "a bigger volume" : "an event order" }

    static func post(_ s: inout GameState, companyID: Int, data d: JSONValue, title: String, talk: Bool) {
        let units = Int(saturating: d["u"].double)
        let body = d["once"].bool
            ? "\(units), delivered once in week \(GameCalendar.weekNumber(d["when"].int))."
            : "\(units) a week for \(d["wk"].int) weeks, \(Figures.percentPoints((d["d"].double * 100).rounded(), decimals: 0)) off."
        var options: [JSONValue] = [.option("Sign", "Take the order.")]
        if talk { options.append(.option("Talk price", "One try at a better price. They may accept, meet halfway or walk away.")) }
        options.append(.option("Decline", "Turn them down. It costs a little goodwill."))
        _ = s.postEvent(kind: "ask", from: d["who"].string, title: title, body: body, companyID: companyID, tone: "n", status: "open",
                        options: options, action: VolumeContracts.action, data: d, expiresWeek: s.week + 2, route: .decision)
    }

    static func accept(_ s: inout GameState, companyID: Int, data d: JSONValue) {
        guard let co = s.company(companyID), co.status == .open else { return }
        if d["once"].bool {
            let when = d["when"].int
            guard when > s.week else {
                s.note("\(d["who"].string) went elsewhere: the answer came too late.", tone: "n", companyID: companyID)
                return
            }
            PrivateDeals.book(&s, companyID: companyID, customer: d["who"].string, units: d["u"].double, week: when, premium: d["pm"].double)
        } else {
            _ = VolumeContracts.sign(&s, companyID: companyID, terms: VolumeContracts.terms(from: d))
        }
    }

    public static func odds(_ co: Company, units: Double) -> (accept: Double, halfway: Double) {
        let size = units / max(1, co.lastWeek.capacity)
        return (clamp(0.15 + co.reputation / 200 - size * 0.5, 0.1, 0.65), 0.35)
    }

    static func answer(_ s: inout GameState, message m: Message, option: Int) {
        let d = m.value("data")
        let canTalk = m.options.count == 3
        if option == 0 { accept(&s, companyID: m.companyID, data: d); return }
        guard let i = s.companyIndex(m.companyID) else { return }
        if !canTalk || option == 2 {
            s.companies[i].reputation = max(0, s.companies[i].reputation - declineGoodwill)
            return
        }
        let chances = odds(s.companies[i], units: d["u"].double)
        var h = HashedRandom("\(s.seed):breqt:\(m.id)")
        let roll = h.next()
        let who = d["who"].string
        guard roll < chances.accept + chances.halfway else {
            s.note("\(who) would not move on the price and walked away.", tone: "bad", companyID: m.companyID)
            return
        }
        let full = roll < chances.accept
        let part = full ? 1.0 : 0.5
        var better = d.object
        if d["once"].bool { better["pm"] = .number(eventPremium * part) }
        else { better["d"] = .number(jsRound(max(0, d["d"].double - talkStep * part) * 1000) / 1000) }
        post(&s, companyID: m.companyID, data: .object(better), title: full ? "\(who) accepts your price" : "\(who) meets you halfway", talk: false)
    }
}
