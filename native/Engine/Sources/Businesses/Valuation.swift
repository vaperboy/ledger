import Foundation
import GameCore
import Finance

public struct NetWorth: Equatable, Sendable {
    public var personal: Double
    public var crypto: Double
    public var funds: Double
    public var companies: Double
    public var luxury: Double
    public var debt: Double
    public var pendingTax: Double
    public var exchange: Double = 0
    /// Your own money of the staged week that has not landed in the account yet (negative = payments still to leave).
    public var arriving: Double = 0
    /// Cash set aside for the player's leading auction bids: still the player's, just not spendable.
    public var heldInBids: Double = 0

    public var totalAssets: Double { personal + arriving + heldInBids + crypto + funds + companies + luxury + exchange }
    public var total: Double { totalAssets - debt - pendingTax }
    public var investments: Double { crypto + funds + exchange }
}

public extension GameState {
    /// The one pooled account: every "Your account" or cash figure, for the player and for every company, reads this.
    var accountBalance: Double { cash }
    /// Money of the staged week still on its way into (or out of) the account; shown beside the balance, never inside it.
    var accountArriving: Double { HeldMoney.playerRemaining(self) }
    /// Cash held back for leading auction bids; the balance above is the free cash without it.
    var accountHeldInBids: Double { rest["aucHold"]?.double ?? 0 }
}

public enum Valuation {
    public static func companyValue(_ co: Company, state s: GameState, trades: any TradeCatalogProviding) -> Double {
        if !co.status.isLive { return 0 }
        guard let bd = trades.facts(for: co.type) else { return 0 }
        let fm = co.value("fm")
        if bd.family == "club", !fm.isNull, !fm["val"].isNull, fm["val"].double != 0 {
            let owed = s.loans.filter { $0.companyID == co.id }.reduce(0) { $0 + $1.balance }
            return jsRound(jsRound(fm["val"].double) - owed + fm["book"].double * 0.8)
        }
        let net = CompanyFigures.assets(co) - CompanyFigures.debts(co, loans: s.loans)
        if bd.id == StartupModel.tradeID { return jsRound(max(0, StartupModel.value(co, state: s, net: net))) }
        let goodwill = goodwill(co, state: s, trades: trades)
        return max(0, jsRound(net + goodwill))
    }

    /// What the company is worth before its loans, never below 0. Net worth adds this and counts every loan in full as debt,
    /// because borrowed money sits in the one pooled account; a value floored after loans would let debt raise net worth.
    public static func valueBeforeLoans(_ co: Company, state s: GameState, trades: any TradeCatalogProviding) -> Double {
        if !co.status.isLive { return 0 }
        guard let bd = trades.facts(for: co.type) else { return 0 }
        let fm = co.value("fm")
        if bd.family == "club", !fm.isNull, !fm["val"].isNull, fm["val"].double != 0 {
            return max(0, jsRound(jsRound(fm["val"].double) + fm["book"].double * 0.8))
        }
        let net = CompanyFigures.assets(co) - CompanyFigures.billsOwed(co)
        if bd.id == StartupModel.tradeID { return jsRound(max(0, StartupModel.value(co, state: s, net: net))) }
        return max(0, jsRound(net + goodwill(co, state: s, trades: trades)))
    }

    /// What the player's companies could be sold for before their loans, counted at the player's share.
    public static func totalCompanyWorth(_ s: GameState, trades: any TradeCatalogProviding) -> Double {
        s.companies.filter { $0.status.isLive }.reduce(0) { $0 + (valueBeforeLoans($1, state: s, trades: trades) + CompanyFigures.billsOwed($1)) * $1.ownership / 100 }
    }

    /// Everything owed: an overdrawn account, every loan and the bills companies have not paid.
    public static func totalOwed(_ s: GameState) -> Double {
        max(0, -s.accountBalance) + s.loans.reduce(0) { $0 + $1.balance } + s.companies.filter { $0.status.isLive }.reduce(0) { $0 + CompanyFigures.billsOwed($1) }
    }

    /// Bankruptcy needs debts larger than the companies are worth: while the companies cover what is owed, nobody forces a sale or closes them.
    public static func canCoverDebts(_ s: GameState, trades: any TradeCatalogProviding) -> Bool {
        totalCompanyWorth(s, trades: trades) > totalOwed(s)
    }

    public static func goodwill(_ co: Company, state s: GameState, trades: any TradeCatalogProviding) -> Double {
        guard let bd = trades.facts(for: co.type) else { return 0 }
        let mult: Double = bd.family == "fin" ? 1.0 : bd.family == "rent" ? 0.0 : bd.family == "energy" ? 5 : (bd.margin > 0.2 ? 5 : 4)
        let ownerLabour = co.managerID == nil ? bd.ownerFTE * co.num("ownWage") * 12 : 0
        let prof = max(0, CompanyFigures.yearlyProfitEstimate(co, currentWeek: s.week) - ownerLabour)
        let trust = min(1, Double(co.monthlyHistory.count) / 24)
        return (co.status == .open && (s.week - co.foundedWeek > 12))
            ? prof * mult * (0.6 + co.reputation / 200) * (co.managerID != nil ? 0.85 : 1) * trust : 0
    }

    public static let youngCompanyWeeks = 8

    /// The government start-up grant paid at a fresh start, 0 for other starts.
    public static func startGrant(_ s: GameState) -> Double { s.rest["start"]?["grant"].double ?? 0 }

    public static func netWorth(_ s: GameState, trades: any TradeCatalogProviding, forGoals: Bool = false) -> NetWorth {
        var crypto = 0.0, funds = 0.0
        let cryptoPrices = s.rest["crypto"]?.object ?? [:]
        let inv = s.rest["inv"] ?? .null
        for (sym, h) in inv["crypto"].object.sorted(by: { $0.key < $1.key }) { crypto += h["q"].double * (cryptoPrices[sym]?["p"].double ?? 0) }
        for d in inv["deposits"].array { funds += d["bal"].double }
        let fundPx = s.rest["fundPx"]?.object ?? [:]
        for (k, h) in inv["funds"].object.sorted(by: { $0.key < $1.key }) { funds += h["q"].double * (fundPx[k]?.double ?? 100) }
        if let fm = s.rest["fm"], !fm.isNull { funds += fm["bal"].double }
        funds += (s.rest["pe56"]?["mine"].array ?? []).filter { $0["st"].string == "live" }.reduce(0) { $0 + $1["nav"].double }

        var companies = 0.0
        for st in s.rest["startups"]?.array ?? [] where st["st"].string == "live" { companies += st["val"].double * st["pct"].double / 100 }
        companies += (s.rest["stakes"]?.array ?? []).reduce(0) { $0 + $1["val"].double }
        companies += GroupStakes.stakesValue(s)
        for co in s.companies where co.status.isLive {
            var v = valueBeforeLoans(co, state: s, trades: trades) + HeldMoney.remaining(s, companyID: co.id)
            if forGoals, s.week - co.foundedWeek < youngCompanyWeeks, co.ownerNetFlow > 0 { v = min(v, co.ownerNetFlow) }
            companies += v * co.ownership / 100
        }
        let lux = (s.rest["lux"]?.array ?? []).filter { $0["co"].isNull || $0["co"].double == 0 }.reduce(0) { $0 + $1["val"].double }
        let debt = s.loans.reduce(0) { $0 + $1.balance }
        // The start-up grant is given, not earned: trophies, milestones and rankings count without it.
        let given: Double = forGoals ? startGrant(s) : 0
        return NetWorth(personal: s.accountBalance - given, crypto: crypto, funds: funds, companies: companies,
                        luxury: lux, debt: debt, pendingTax: s.tax.pending, exchange: PublicExchange.holdingsValue(s), arriving: s.accountArriving, heldInBids: s.accountHeldInBids)
    }
}
