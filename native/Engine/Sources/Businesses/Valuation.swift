import Foundation
import GameCore
import Finance
import Ventures

public struct NetWorth: Equatable, Sendable {
    public var personal: Double
    public var crypto: Double
    public var funds: Double
    public var companies: Double
    public var luxury: Double
    public var debt: Double
    public var pendingTax: Double
    public var exchange: Double = 0
    public var heldInBids: Double = 0

    public var totalAssets: Double { personal + heldInBids + crypto + funds + companies + luxury + exchange }
    public var total: Double { totalAssets - debt - pendingTax }
    public var investments: Double { crypto + funds + exchange }
}

public extension GameState {
    var accountBalance: Double { cash }
    var accountHeldInBids: Double { rest["aucHold"]?.double ?? 0 }
}

public enum Valuation {
    public static let standardMultiple: Double = ServerValuationRules.profitMultiple

    public static func companyValue(_ co: Company, state s: GameState, trades: any TradeCatalogProviding) -> Double {
        worth(co, state: s, trades: trades, loans: s.debt(onAssetsOf: co.id))
    }

    public static func valueBeforeLoans(_ co: Company, state s: GameState, trades: any TradeCatalogProviding) -> Double {
        worth(co, state: s, trades: trades, loans: 0)
    }

    public static func worth(yearlyProfit: Double, multiple: Double, assets: Double, debts: Double) -> Double {
        jsRound(max(0, assets + max(0, yearlyProfit) * multiple - debts))
    }

    public static func tradeMultiple(_ bd: TradeFacts) -> Double {
        switch bd.family {
        case "rent": return 0
        case "fin": return 1
        case "energy": return standardMultiple
        default: return standardMultiple
        }
    }

    public static func multiple(trade: Double, reputation: Double) -> Double {
        trade * (0.6 + clamp(reputation, 0, 100) / 200)
    }

    public static func recentYearlyProfit(_ co: Company, week: Int) -> Double {
        if co.activityHistory.count >= 3 { return CompanyFigures.yearlyProfitEstimate(co, currentWeek: week) }
        let last = week - 1
        let opened = co.openedWeek ?? co.foundedWeek
        let month = GameCalendar.monthIndex(week: last)
        var weeks = 0
        while last - weeks >= opened, GameCalendar.monthIndex(week: last - weeks) == month { weeks += 1 }
        return weeks > 0 ? PeriodTotals.profit(co.activity.month) * 52 / Double(weeks) : 0
    }

    public static func earningsValue(_ co: Company, state s: GameState, trades: any TradeCatalogProviding) -> Double {
        guard let bd = trades.facts(for: co.type) else { return 0 }
        return worth(yearlyProfit: tradingProfit(co, week: s.week), multiple: multiple(trade: tradeMultiple(bd), reputation: co.reputation), assets: 0, debts: 0)
    }

    public static let trackRecordWeeks = ServerValuationRules.minAgeWeeks

    public static func tradingProfit(_ co: Company, week: Int) -> Double {
        guard co.status == .open, week - (co.openedWeek ?? co.foundedWeek) >= trackRecordWeeks else { return 0 }
        return recentYearlyProfit(co, week: week)
    }

    static func worth(_ co: Company, state s: GameState, trades: any TradeCatalogProviding, loans: Double) -> Double {
        if !co.status.isLive { return 0 }
        guard let bd = trades.facts(for: co.type) else { return 0 }
        let fm = co.value(CompanyKey.tradeModel)
        if bd.family == "club", !fm.isNull, !fm["val"].isNull, fm["val"].double != 0 {
            return max(0, jsRound(jsRound(fm["val"].double) - loans + fm["book"].double * 0.8))
        }
        let assets = CompanyFigures.assets(co, in: s), debts = CompanyFigures.billsOwed(co, bills: s.bills) + loans
        if bd.id == StartupModel.tradeID { return jsRound(max(0, StartupModel.value(co, state: s, net: assets - debts))) }
        return worth(yearlyProfit: tradingProfit(co, week: s.week), multiple: multiple(trade: tradeMultiple(bd), reputation: co.reputation), assets: assets, debts: debts)
    }

    public static func totalCompanyWorth(_ s: GameState, trades: any TradeCatalogProviding) -> Double {
        s.companies.filter { $0.status.isLive }.reduce(0) { $0 + (valueBeforeLoans($1, state: s, trades: trades) + CompanyFigures.billsOwed($1, bills: s.bills)) * $1.ownership / 100 }
    }

    public static func totalOwed(_ s: GameState) -> Double {
        max(0, -s.accountBalance) + s.loans.reduce(0) { $0 + $1.balance } + s.companies.filter { $0.status.isLive }.reduce(0) { $0 + CompanyFigures.billsOwed($1, bills: s.bills) }
    }

    public static func canCoverDebts(_ s: GameState, trades: any TradeCatalogProviding) -> Bool {
        totalCompanyWorth(s, trades: trades) > totalOwed(s)
    }

    public static let youngCompanyWeeks = 8

    public static func startGrant(_ s: GameState) -> Double { s.rest[StateKey.startingStory]?["grant"].double ?? 0 }

    static func isBuildAsset(_ record: HoldingRecord) -> Bool {
        record.ref.kind == .plot || record.ref.kind == .stockLot || (record.ref.kind == .equipment && record.detail["pm"] != nil)
    }

    public static func netWorth(_ s: GameState, trades: any TradeCatalogProviding, forGoals: Bool = false) -> NetWorth {
        var crypto = 0.0, funds = 0.0
        let cryptoPrices = s.rest[StateKey.crypto]?.object ?? [:]
        let inv = s.rest[StateKey.investments] ?? .null
        for (sym, h) in inv["crypto"].object.sorted(by: { $0.key < $1.key }) { crypto += h["q"].double * (cryptoPrices[sym]?["p"].double ?? 0) }
        for d in inv["deposits"].array { funds += d["bal"].double }
        let fundPx = s.rest["fundPx"]?.object ?? [:]
        for (k, h) in inv["funds"].object.sorted(by: { $0.key < $1.key }) { funds += h["q"].double * (fundPx[k]?.double ?? 100) }
        if let fm = s.rest[StateKey.financeManager], !fm.isNull { funds += fm["bal"].double }
        funds += (s.rest[StateKey.privateEquity]?["mine"].array ?? []).filter { $0["st"].string == "live" }.reduce(0) { $0 + $1["nav"].double }

        var companies = 0.0
        companies += (s.rest[StateKey.minorityStakes]?.array ?? []).reduce(0) { $0 + $1["val"].double }
        companies += GroupStakes.stakesValue(s)
        for co in s.companies where co.status.isLive {
            var v = valueBeforeLoans(co, state: s, trades: trades)
            if forGoals, s.week - co.foundedWeek < youngCompanyWeeks, co.ownerNetFlow > 0 { v = min(v, co.ownerNetFlow) }
            companies += v * co.ownership / 100
        }
        companies += s.holdings.idle(of: s.playerOwner, kind: .building).reduce(0) { $0 + ($1.detail[BuildingDetail.value]?.double ?? $1.detail["val"]?.double ?? 0) }
        let buildAssets = s.holdings.held(by: s.playerOwner).filter { isBuildAsset($0) }
        let stockInLots = buildAssets.filter { $0.ref.kind == .stockLot }.reduce(0) { $0 + ($1.detail[BuildingDetail.value]?.double ?? 0) }
        let stockInCompanies = s.companies.filter { $0.status.isLive }.reduce(0) { $0 + $1.inventory * $1.ownership / 100 }
        companies += buildAssets.filter { $0.ref.kind != .stockLot }.reduce(0) { $0 + ($1.detail[BuildingDetail.value]?.double ?? 0) } + stockInLots - stockInCompanies
        let lux = (s.rest[StateKey.luxury]?.array ?? []).filter { $0["co"].isNull || $0["co"].double == 0 }.reduce(0) { $0 + $1["val"].double }
        let debt = s.loans.reduce(0) { $0 + $1.balance }
        let given: Double = forGoals ? startGrant(s) : 0
        return NetWorth(personal: s.accountBalance - given, crypto: crypto, funds: funds, companies: companies,
                        luxury: lux, debt: debt, pendingTax: s.tax.pending, exchange: PublicExchange.holdingsValue(s) + PlayerStakes.value(s) + VentureStakes.value(s), heldInBids: s.accountHeldInBids)
    }
}
