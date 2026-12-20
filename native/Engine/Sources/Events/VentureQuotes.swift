import Foundation
import GameCore
import Countries
import Finance
import Businesses

public enum VentureSale {
    public static let askLowest = 0.5, askHighest = 1.4

    public struct Quote: Equatable, Sendable {
        public var ok: Bool
        public var reason: String
        public var fraction: Double
        public var fairValue: Double
        public var factor: Double
        public var proceeds: Double
        public var costBasis: Double
        public var taxableGain: Double
        public var askLowest: Double, askHighest: Double
        public var remainingPercent: Double
        public var closesStake: Bool
        public var keepsBoardSeat: Bool

        static func unavailable(_ why: String) -> Quote {
            Quote(ok: false, reason: why, fraction: 0, fairValue: 0, factor: 0, proceeds: 0, costBasis: 0, taxableGain: 0, askLowest: 0, askHighest: 0, remainingPercent: 0, closesStake: false, keepsBoardSeat: false)
        }
    }

    public enum Outcome: Equatable, Sendable {
        case sold(Double)
        case counter(Double)
        case declined(String)
        case unavailable(String)

        public var proceeds: Double { if case .sold(let p) = self { return p }; return 0 }
    }

    static func resolve(quoted: Double, askMultiplier: Double?, reservation: Double, coolingDown: Bool) -> Outcome {
        guard let a = askMultiplier, abs(a - 1) > 1e-9 else { return .sold(quoted) }
        let m = clamp(a, askLowest, askHighest)
        let ask = jsRound(quoted * m)
        if m <= 1 { return .sold(ask) }
        let most = (quoted * reservation).rounded(.down)
        if ask <= most { return .sold(ask) }
        if coolingDown { return .declined("The buyer will not talk again this week.") }
        if m <= reservation + 0.12, most > quoted { return .counter(most) }
        return .declined("The buyer walks away from that price.")
    }
}

public extension PrivateEquity {
    struct CommitCheck: Equatable {
        public var offerID: String
        public var name: String
        public var amount: Double
        public var minimum: Double
        public var netWorth: Double
        public var requiredNetWorth: Double
        public var largestCommitment: Double
        public var result: CommitResult
    }
    static let netWorthMultiple = 1.5

    static func commitCheck(_ s: GameState, offerID: String, amount: Double, data: GameData) -> CommitCheck {
        guard let o = (s.rest[StateKey.privateEquity]?["offers"].array ?? []).first(where: { $0["id"].string == offerID }) else {
            return CommitCheck(offerID: offerID, name: "", amount: 0, minimum: 0, netWorth: 0, requiredNetWorth: 0, largestCommitment: 0, result: .gone)
        }
        let amt = jsRound(amount)
        let nw = Valuation.netWorth(s, trades: data.catalog).total
        let result: CommitResult = amt < jsRound(o["min"].double) ? .tooSmall : nw < amt * netWorthMultiple ? .notRichEnough : .ok
        return CommitCheck(offerID: offerID, name: o["n"].string, amount: amt, minimum: o["min"].double, netWorth: nw, requiredNetWorth: amt * netWorthMultiple,
                           largestCommitment: max(0, (nw / netWorthMultiple).rounded(.down)), result: result)
    }

    static func buyerReservation(_ s: GameState, _ f: JSONValue) -> Double {
        var r = HashedRandom("\(s.seed):pe-sale:\(f["id"].int):\(s.week)")
        let d = discount(f, s)
        return (1 - d * (0.3 + 0.5 * r.next())) / (1 - d)
    }

    static func sellQuote(_ s: GameState, fundID: Int) -> VentureSale.Quote {
        guard let f = (s.rest[StateKey.privateEquity]?["mine"].array ?? []).first(where: { $0["id"].int == fundID && $0["st"].string == "live" }) else { return .unavailable("That fund stake is not for sale.") }
        let get = jsRound(f["nav"].double * (1 - discount(f, s)))
        let gain = max(0, f["dist"].double + get - f["paid"].double) - f["taxed"].double
        return VentureSale.Quote(ok: true, reason: "", fraction: 1, fairValue: f["nav"].double, factor: 1 - discount(f, s), proceeds: get, costBasis: f["paid"].double, taxableGain: max(0, gain),
                                 askLowest: jsRound(get * VentureSale.askLowest), askHighest: jsRound(get * VentureSale.askHighest), remainingPercent: 0, closesStake: true, keepsBoardSeat: false)
    }

    @discardableResult
    static func sellStakeAsking(_ s: inout GameState, fundID: Int, askMultiplier: Double?) -> VentureSale.Outcome? {
        guard var pe = s.rest[StateKey.privateEquity], var mine = Optional(pe["mine"].array), let k = mine.firstIndex(where: { $0["id"].int == fundID && $0["st"].string == "live" }) else { return nil }
        var f = mine[k]
        let q = sellQuote(s, fundID: fundID)
        let outcome = VentureSale.resolve(quoted: q.proceeds, askMultiplier: askMultiplier, reservation: buyerReservation(s, f), coolingDown: f["nHi"].int == s.week)
        guard case .sold(let get) = outcome else {
            if case .declined = outcome { f["nHi"] = .number(Double(s.week)); mine[k] = f; pe["mine"] = .array(mine); s.rest[StateKey.privateEquity] = pe }
            return outcome
        }
        Payments.playerReceives(&s, get, label: "Sold on the secondary market: \(f["n"].string)")
        let gain = max(0, f["dist"].double + get - f["paid"].double) - f["taxed"].double
        if gain > 0 { s.tax.gains += gain }
        f["dist"] = .number(f["dist"].double + get); f["nav"] = 0; f["st"] = "sold"
        mine[k] = f; pe["mine"] = .array(mine); s.rest[StateKey.privateEquity] = pe
        return outcome
    }
}
