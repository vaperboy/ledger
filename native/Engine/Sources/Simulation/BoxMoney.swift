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

    /// The most one sale can pay: the asking cap on a legendary piece, in local money.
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
    /// Cash taken out of the personal balance for the player's leading auction bids, so no other spending can use it.
    static func held(_ s: GameState) -> Double { s.rest["aucHold"]?.double ?? 0 }

    /// Sets the held amount to the bids the player leads now: cash moves out of or back into the balance by the difference only.
    static func hold(_ s: inout GameState, units: Int, currency cur: Currency) {
        let target: Double = jsRound(Double(max(0, units)) * cur.rate)
        let diff: Double = target - held(s)
        guard diff != 0 else { return }
        Ledger.moveRaw(&s, .me, -diff)
        if target > 0 { s.rest["aucHold"] = .number(target) } else { s.rest["aucHold"] = nil }
    }
}

public extension GameEngine {
    /// Auction money free to spend: the balance, which already leaves out the cash held in bids.
    var auctionCash: Int { max(0, Int((state.cash / homeCurrency.rate).rounded(.down))) }

    /// Auction money held in the leading bids, in the same units as bids.
    var auctionHeld: Int { max(0, Int((AuctionCash.held(state) / homeCurrency.rate).rounded())) }

    /// Free plus held: the figure the bid rules and the server compare bids against, as they count the leading bids themselves.
    var auctionBalance: Int { auctionCash + auctionHeld }

    /// Holds exactly the bids the player leads (in bid units): cash moves out of the balance, or back into it, by the difference.
    mutating func syncAuctionHold(_ units: Int) {
        let cur: Currency = homeCurrency
        update { s, _, _ in AuctionCash.hold(&s, units: units, currency: cur) }
    }


    /// Local money per unit of game money, so gold-based values follow the game's exchange rate only.
    var auctionPriceLevel: Double { 1 / homeCurrency.rate }

    /// A box cash prize as the player would be paid it, in their own money.
    func boxCashText(_ amount: Int) -> String { homeCurrency.display(jsRound(homeCurrency.scaledPrice(Double(amount)))) }

    @discardableResult
    mutating func settleAuctionCash(_ local: Int, claimID: String, label: String) -> Double? {
        var paid: Double?
        let cur: Currency = homeCurrency
        update { s, _, _ in paid = AuctionCash.settle(&s, local: local, claimID: claimID, label: label, currency: cur) }
        return paid
    }
}
