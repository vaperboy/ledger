import Foundation
import GameCore
import Countries
import Finance

public enum BoxMoney {
    public static let label = "Prize from a box"
    static let rememberLimit = 200

    @discardableResult
    public static func claim(_ s: inout GameState, amount: Int, claimID: String, currency cur: Currency) -> Double? {
        guard amount > 0, amount <= BoxOdds.moneyCap, !claimID.isEmpty else { return nil }
        var seen: [JSONValue] = (s.rest["boxm"] ?? .null).array
        if seen.contains(where: { $0.string == claimID }) { return nil }
        let cash: Double = jsRound(cur.scaledPrice(Double(amount)))
        guard cash > 0 else { return nil }
        seen.append(.string(claimID))
        if seen.count > rememberLimit { seen.removeFirst(seen.count - rememberLimit) }
        s.rest["boxm"] = .array(seen)
        Ledger.move(&s, .me, cash, why: label)
        return cash
    }
}

public extension GameEngine {
    @discardableResult
    mutating func claimBoxMoney(_ amount: Int, claimID: String) -> Double? {
        var paid: Double?
        let cur: Currency = homeCurrency
        update { s, _, _ in paid = BoxMoney.claim(&s, amount: amount, claimID: claimID, currency: cur) }
        return paid
    }
}

public enum AuctionCash {
    static let rememberLimit = 200

    public static func maxProceeds(currency cur: Currency) -> Int {
        AuctionRules.maxAsk(value: AuctionMarket.suggestedStart(.legendary, priceLevel: 1 / max(cur.rate, 0.000_001)))
    }

    @discardableResult
    public static func settle(_ s: inout GameState, local: Int, claimID: String, label: String, currency cur: Currency) -> Double? {
        guard local != 0, !claimID.isEmpty else { return nil }
        guard local <= maxProceeds(currency: cur) else { return nil }
        var seen: [JSONValue] = (s.rest["aucm"] ?? .null).array
        if seen.contains(where: { $0.string == claimID }) { return nil }
        let cash: Double = jsRound(Double(local) * cur.rate)
        guard cash != 0 else { return nil }
        seen.append(.string(claimID))
        if seen.count > rememberLimit { seen.removeFirst(seen.count - rememberLimit) }
        s.rest["aucm"] = .array(seen)
        Ledger.move(&s, .me, cash, why: label)
        return cash
    }
}

extension AuctionCash {
    static func held(_ s: GameState) -> Double { s.accountHeldInBids }

    static func hold(_ s: inout GameState, units: Int, currency cur: Currency) {
        let target: Double = jsRound(Double(max(0, units)) * cur.rate)
        let diff: Double = target - held(s)
        guard diff != 0 else { return }
        Ledger.moveRaw(&s, .me, -diff)
        if target > 0 { s.rest["aucHold"] = .number(target) } else { s.rest["aucHold"] = nil }
    }
}

public extension GameEngine {
    var auctionCash: Int { max(0, Int((state.cash / homeCurrency.rate).rounded(.down))) }

    var auctionHeld: Int { max(0, Int((AuctionCash.held(state) / homeCurrency.rate).rounded())) }

    var auctionBalance: Int { auctionCash + auctionHeld }

    mutating func syncAuctionHold(_ units: Int) {
        let cur: Currency = homeCurrency
        update { s, _, _ in AuctionCash.hold(&s, units: units, currency: cur) }
    }


    var auctionPriceLevel: Double { 1 / homeCurrency.rate }

    func boxCashText(_ amount: Int) -> String { homeCurrency.display(jsRound(homeCurrency.scaledPrice(Double(amount)))) }

    @discardableResult
    mutating func settleAuctionCash(_ local: Int, claimID: String, label: String) -> Double? {
        var paid: Double?
        let cur: Currency = homeCurrency
        update { s, _, _ in paid = AuctionCash.settle(&s, local: local, claimID: claimID, label: label, currency: cur) }
        return paid
    }
}
