import Foundation
import GameCore

public enum SupplierTalk {
    public enum Reply: Equatable, Sendable {
        case accepted(price: Double)
        case counter(price: Double, isFinal: Bool)
        case refused
        case walkedAway
    }

    public struct Standing: Equatable, Sendable {
        public var asking: Double
        public var floor: Double
        public var rounds: Int
        public var lastCounter: Double
        public var isClosed: Bool
    }

    static func position(listed: Double, choice: SupplierRules.Choice, seller: String, temperament t: Negotiation.Temperament, good: GoodID) -> Negotiation.Position {
        let opening = SupplierRules.askingPrice(listed: listed, choice)
        var p = Negotiation.position(opening: opening, direction: .higher, temperament: t, key: "sup:\(seller):\(good.rawValue)")
        let floor = SupplierRules.floorPrice(listed: listed)
        p.reservation = max(floor, p.reservation)
        p.opening = max(p.opening, p.reservation)
        return p
    }

    static func temperament(seller: String) -> Negotiation.Temperament {
        Negotiation.temperament(personality: nil, key: "sup:\(seller)")
    }

    public static func standing(_ s: GameState, companyID: Int, good: GoodID, seller: String, listed: Double, choice: SupplierRules.Choice) -> Standing {
        let st = SupplierBook.talk(s, companyID: companyID, good: good, seller: seller)
        let p = position(listed: listed, choice: choice, seller: seller, temperament: temperament(seller: seller), good: good)
        let t = temperament(seller: seller)
        let closed = st.round >= Negotiation.patience(rank: "deal", temperament: t)
        return Standing(asking: SupplierRules.askingPrice(listed: listed, choice), floor: p.reservation, rounds: st.round, lastCounter: st.counter, isClosed: closed)
    }

    public static func offer(_ s: inout GameState, companyID: Int, good: GoodID, seller: String, listed: Double, choice: SupplierRules.Choice, price: Double) -> Reply {
        let t = temperament(seller: seller)
        let p = position(listed: listed, choice: choice, seller: seller, temperament: t, good: good)
        var st = SupplierBook.talk(s, companyID: companyID, good: good, seller: seller)
        let reply = Negotiation.respond(offer: price, position: p, temperament: t, rank: "deal", state: &st, week: s.week, step: 0.01, random: &s.random)
        SupplierBook.saveTalk(&s, companyID: companyID, good: good, seller: seller, st)
        switch reply.answer {
        case .accept: return .accepted(price: SupplierRules.cents(price))
        case .counter(let c): return .counter(price: max(p.reservation, c.amount), isFinal: c.isFinal)
        case .refuse: return .refused
        case .walkAway: return .walkedAway
        }
    }

    public static func atAsking(listed: Double, choice: SupplierRules.Choice) -> Double { SupplierRules.askingPrice(listed: listed, choice) }
}
