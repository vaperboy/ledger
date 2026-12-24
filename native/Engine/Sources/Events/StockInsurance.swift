import Foundation
import GameCore
import Countries
import Finance
import Businesses

public enum StockInsurance {
    public static func eventsOn(_ s: GameState) -> Bool { s.rest[StateKey.leagues]?["events"].bool ?? false }
    public static func setEventsOn(_ s: inout GameState, _ on: Bool) {
        var lg = s.rest[StateKey.leagues] ?? .object([:])
        lg["events"] = .bool(on)
        s.rest[StateKey.leagues] = lg
    }

    public struct Settlement: Equatable, Sendable {
        public var loss: Double
        public var paid: Double
        public var net: Double { loss - paid }
    }

    @discardableResult
    public static func settle(_ s: inout GameState, companyID: Int, amount: Double, data: GameData, kind: CoverKind = .fire) -> Settlement {
        guard let i = s.companyIndex(companyID) else { return Settlement(loss: 0, paid: 0) }
        guard !amount.isNaN else { return Settlement(loss: 0, paid: 0) }
        let loss = min(jsRound(max(0, amount)), max(0, s.companies[i].inventory))
        guard loss > 0 else { return Settlement(loss: 0, paid: 0) }
        s.companies[i].inventory -= loss
        Payments.book(&s, companyID: companyID, category: "loss", amount: loss)
        let paid = Cover.claim(&s, companyID: companyID, kind, damage: loss, data: data)
        return Settlement(loss: loss, paid: paid)
    }

    public static func weekly(_ s: inout GameState, data: GameData) {
        let rolls = eventsOn(s)
        for i in s.companies.indices where s.companies[i].status == .open {
            let id = s.companies[i].id
            guard rolls, s.companies[i].inventory > 0 else { continue }
            var r = HashedRandom("\(s.seed):stk:\(s.week):\(id)")
            let kinds: [(name: String, chance: Double, low: Double, high: Double, text: String)] = [
                ("fire", 0.0012, 0.25, 0.9, "A fire at"),
                ("water", 0.003, 0.05, 0.3, "Water damage at"),
                ("theft", 0.004, 0.03, 0.2, "A theft at"),
            ]
            for k in kinds {
                let hit = r.next() < k.chance
                let share = k.low + (k.high - k.low) * r.next()
                guard hit else { continue }
                let co = s.companies[i]
                let cover: CoverKind = k.name == "theft" ? .theft : .fire
                let insured = Cover.isOn(co, cover)
                let title = k.name == "fire" ? "Fire in the stock room" : k.name == "water" ? "Water damage to stock" : "Stock stolen"
                let st = settle(&s, companyID: id, amount: co.inventory * share, data: data, kind: cover)
                let cur = World(state: s, data: data).currency(s.companies[i])
                let tail = insured ? "A claim for \(cur.amount(st.paid)) is open; you bear \(cur.amount(st.net))." : "It was not insured: \(cur.amount(st.loss)) is a loss."
                let body = "\(k.text) \(co.name) destroyed stock worth \(cur.amount(st.loss)). \(tail)"
                s.addMessage(kind: "info", from: "Your insurer", title: title,
                             body: body, companyID: id, tone: "bad")
                break
            }
        }
    }
}
