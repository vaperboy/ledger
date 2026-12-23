import Foundation
import GameCore
import Countries
import Finance
import Businesses

public enum StockInsurance {
    public static let product = "stock"
    static let yearlyRate = 0.012

    public static func isInsured(_ co: Company) -> Bool { co.value(CompanyKey.insurance)[product].bool }

    public static func eventsOn(_ s: GameState) -> Bool { s.rest[StateKey.leagues]?["events"].bool ?? false }
    public static func setEventsOn(_ s: inout GameState, _ on: Bool) {
        var lg = s.rest[StateKey.leagues] ?? .object([:])
        lg["events"] = .bool(on)
        s.rest[StateKey.leagues] = lg
    }

    public static func excess(_ cur: Currency) -> Double { cur.scaledPrice(10000) }

    public static func weeklyPremium(_ co: Company) -> Double {
        guard isInsured(co), co.inventory > 0 else { return 0 }
        return jsRound(co.inventory * yearlyRate / 52 * Advisers.premiumFactor(co))
    }

    public static func estimatedWeeklyPremium(_ co: Company) -> Double {
        guard co.inventory > 0 else { return 0 }
        return jsRound(co.inventory * yearlyRate / 52 * Advisers.premiumFactor(co))
    }

    public struct Settlement: Equatable, Sendable {
        public var loss: Double
        public var paid: Double
        public var net: Double { loss - paid }
    }

    @discardableResult
    public static func settle(_ s: inout GameState, companyID: Int, amount: Double, data: GameData, title: String = "Lost stock") -> Settlement {
        guard let i = s.companyIndex(companyID) else { return Settlement(loss: 0, paid: 0) }
        guard !amount.isNaN else { return Settlement(loss: 0, paid: 0) }
        let loss = min(jsRound(max(0, amount)), max(0, s.companies[i].inventory))
        guard loss > 0 else { return Settlement(loss: 0, paid: 0) }
        let held = s.companies[i]
        s.companies[i].inventory -= loss
        Payments.book(&s, companyID: companyID, category: "loss", amount: loss)
        var paid = 0.0
        if isInsured(s.companies[i]) {
            let cur = World(state: s, data: data).currency(s.companies[i])
            paid = Claims.file(&s, ClaimDraft(companyID: companyID, product: product, title: title, place: held.name, damage: loss, approved: max(0, loss - excess(cur)),
                                              insured: CoverLimits.insuredAmount(held, product: product, World(state: s, data: data)),
                                              reliability: Advisers.payoutReliability(held), book: "loss"))
        }
        return Settlement(loss: loss, paid: paid)
    }

    public static func weekly(_ s: inout GameState, data: GameData) {
        let rolls = eventsOn(s)
        for i in s.companies.indices where s.companies[i].status == .open {
            let id = s.companies[i].id
            let premium = weeklyPremium(s.companies[i])
            if premium > 0 { Payments.companyPays(&s, companyID: id, amount: premium, category: "ins", label: "Stock insurance premium") }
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
                let insured = isInsured(co)
                let title = k.name == "fire" ? "Fire in the stock room" : k.name == "water" ? "Water damage to stock" : "Stock stolen"
                let st = settle(&s, companyID: id, amount: co.inventory * share, data: data, title: title)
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
