import Foundation
import GameCore
import Countries
import Finance
import Businesses

public enum CompanySale {
    public static let youngWeeks = 52

    public static func estimatedValue(_ s: GameState, companyID: Int, data: GameData) -> Double {
        guard let co = s.company(companyID) else { return 0 }
        return max(0, Valuation.companyValue(co, state: s, trades: data.catalog))
    }

    public static func canSell(_ s: GameState, companyID: Int) -> Bool { SaleListings.canSell(s, companyID: companyID) }

    @discardableResult
    static func complete(_ s: inout GameState, companyIndex i: Int, buyer: String, price: Double, data: GameData, context fc: FinanceContext) -> Double? {
        guard s.companies[i].status.isLive, SaleListings.boardBlock(s, companyID: s.companies[i].id) == nil else { return nil }
        let co = s.companies[i]
        var end = CompanyEnd(s, co, kind: .sold)
        end.price = price > 0 ? price : nil
        end.buyer = buyer
        let mine = co.ownership / 100
        let proceeds = jsRound(price * mine)
        let shortfall = loansNotTakenOver(s, co, data: data)
        let gain = max(0, proceeds - shortfall - max(0, co.injectedCapital) * mine)
        Payments.ownerReceivesSale(&s, from: co, amount: proceeds, gain: gain, label: "Sold \(co.name) (\(buyer))")
        VentureCompanyHook.settle(&s, companyID: co.id, proceeds: proceeds)
        if shortfall > 0 { Payments.playerPays(&s, shortfall, label: "Loans of \(co.name) repaid on sale", companyID: co.id) }
        for l in s.loans(onAssetsOf: co.id) { Banking.close(loanID: l.id, repaid: l.balance, state: &s) }
        s.endContracts(ofBusiness: co.id)
        s.releaseEquipmentAndVehicles(of: co.id)
        s.removeMarketStock(ofBusiness: co.id)
        s.removeOwnedBuildings(of: co.id)
        s.endLeasedBuildings(of: co.id)
        ShareLog.add(&s, i, .companySold, name: buyer, percent: co.ownership, amount: proceeds)
        s.companies[i].status = .sold
        s.companies[i].end = end
        s.stats.companiesSold += 1
        for k in s.messages.indices where s.messages[k].companyID == co.id && s.messages[k].status == "open" { s.messages[k].set("status", "done") }
        s.note("Sold \(co.name) for \(fc.homeCurrency(s).amount(proceeds)) to \(buyer).", tone: "good")
        if buyer != "Dissolution" { JointVenture.announceSale(&s, company: co, price: price, buyer: buyer, context: fc) }
        return proceeds
    }

    public static func loansNotTakenOver(_ s: GameState, _ co: Company, data: GameData) -> Double {
        let owed = s.debt(onAssetsOf: co.id)
        guard owed > 0 else { return 0 }
        return jsRound(max(0, owed - Valuation.valueBeforeLoans(co, state: s, trades: data.catalog)))
    }

    static func sellPart(_ s: inout GameState, companyIndex i: Int, pct: Double, amount: Double, buyer: String, data: GameData, context fc: FinanceContext) {
        let co = s.companies[i]
        let t = CapTable.table(co)
        let moved = CapTable.sellFromYou(&s, i, shares: Int(saturating: (Double(t.you) * pct / 100).rounded()), to: buyer, paid: amount)
        let pts = Double(moved) / Double(t.total) * 100
        Payments.ownerReceivesSale(&s, from: co, amount: amount, gain: amount - co.injectedCapital * pts / 100, label: "Sold \(Figures.percentPoints(pct, decimals: 0)) of \(co.name)")
        if pts >= 20 { Funding.addBoardSeats(&s, i, 1) }
        s.note("Sold \(Figures.percentPoints(pct, decimals: 0)) of your shares in \(co.name) to \(buyer) for \(fc.currency(co.countryCode, s).amount(amount)).", tone: "good", companyID: co.id)
    }

    public static func weekly(_ s: inout GameState, context fc: FinanceContext) {
        var keep: [JSONValue] = []
        for d in s.rest["deferred"]?.array ?? [] {
            guard s.week >= d["w"].int else { keep.append(d); continue }
            Payments.playerReceives(&s, jsRound(d["amt"].double), label: "Paid back for \(d["name"].string)")
            s.note("The money still owed for \(d["name"].string) has been paid.", tone: "good")
        }
        s.rest["deferred"] = keep.isEmpty ? nil : .array(keep)
        announceClosedListings(&s)
    }

    static func announceClosedListings(_ s: inout GameState) {
        guard let closed = s.rest[StateKey.closedSaleListings]?.array else { return }
        s.rest[StateKey.closedSaleListings] = nil
        for entry in closed {
            let name = entry["name"].string
            s.addMessage(from: "Marketplace", title: "The old sale of \(name) was closed",
                         body: "Selling now happens in Marketplace only. No money moved and \(name) is still yours. List it in Marketplace to sell it.", companyID: entry["co"].int)
        }
    }

    public struct PublicQuote: Equatable, Sendable {
        public var pct: Int
        public var companyValue: Double
        public var expected: Double
        public var fee: Double
        public var tax: Double
        public var youGet: Double
        public var ownershipAfter: Double
        public var problem: String?
        public var lines: [String]
    }

    public static func publicQuote(_ s: GameState, companyID: Int, pct: Int, data: GameData, context fc: FinanceContext) -> PublicQuote? {
        guard let co = s.company(companyID) else { return nil }
        let p = min(100, max(10, pct))
        let value = max(0, Valuation.companyValue(co, state: s, trades: data.catalog))
        var q = PublicQuote(pct: p, companyValue: value, expected: 0, fee: 0, tax: 0, youGet: 0, ownershipAfter: co.ownership * (1 - Double(p) / 100),
                            problem: PublicCompany.problem(s, companyID: companyID, pct: p, data: data, context: fc), lines: [])
        if let o = PublicCompany.offering(s, companyID: companyID, pct: p, data: data, context: fc) {
            q.expected = o.gross; q.fee = o.fee; q.tax = o.tax; q.youGet = o.net; q.ownershipAfter = o.ownershipAfter
            q.lines = ["New owners buy at \(Figures.percent(PublicCompany.discount, decimals: 0)) under the fair price. You keep control while you hold more than half.",
                       "After the listing the company publishes results every quarter and the board pays a dividend by the payout you choose."]
        }
        return q
    }

    public enum StartResult: Equatable, Sendable { case started, refused(String) }

    @discardableResult
    public static func goPublic(_ s: inout GameState, companyID: Int, pct: Int, data: GameData, context fc: FinanceContext) -> StartResult {
        guard let q = publicQuote(s, companyID: companyID, pct: pct, data: data, context: fc) else { return .refused("No such company.") }
        if let why = q.problem { return .refused(why) }
        if let why = PublicCompany.goPublic(&s, companyID: companyID, pct: q.pct, data: data, context: fc) { return .refused(why) }
        return .started
    }
}
