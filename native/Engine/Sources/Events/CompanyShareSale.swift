import Foundation
import GameCore
import Countries
import Finance
import Businesses

extension CompanySale {
    public static let smallestShareSold = 1
    public static let keptShare = 1.0

    public static func largestShareSold(_ s: GameState, companyID: Int) -> Int {
        guard let co = s.company(companyID) else { return 0 }
        return max(0, Int(saturating: (co.ownership - keptShare).rounded(.down)))
    }

    public static func shareProblem(_ s: GameState, companyID: Int, percent: Int) -> String? {
        guard let co = s.company(companyID), canSell(s, companyID: companyID) else { return "That business cannot be sold now." }
        if let why = SaleListings.boardBlock(s, companyID: companyID) { return why }
        if s.openContracts(ofBusiness: companyID).contains(where: { $0.state == .late }) { return "\(co.name) is frozen until its late payments are paid." }
        if Shareholders.isBlocked(s, companyID: companyID) { return "The other owners block big moves for now." }
        let largest = largestShareSold(s, companyID: companyID)
        if largest < smallestShareSold { return "You must keep at least \(Int(keptShare))% of \(co.name)." }
        if percent < smallestShareSold || percent > largest { return "A share between \(smallestShareSold)% and \(largest)% can be sold. You must keep at least \(Int(keptShare))%." }
        return nil
    }

    @discardableResult
    public static func completeMarketShareSale(_ s: inout GameState, companyID: Int, percent: Int, price: Double, received: Double, buyer: String, context fc: FinanceContext) -> Bool {
        guard shareProblem(s, companyID: companyID, percent: percent) == nil, let i = s.companyIndex(companyID) else { return false }
        let co = s.companies[i]
        let table = CapTable.table(co)
        let shares = Int(saturating: (Double(table.total) * Double(percent) / 100).rounded())
        let moved = CapTable.sellFromYou(&s, i, shares: shares, to: buyer, paid: price)
        guard moved > 0 else { return false }
        let points = Double(moved) / Double(table.total) * 100
        s.tax.gains += max(0, received - co.injectedCapital * points / 100)
        if points >= 20 { Funding.addBoardSeats(&s, i, 1) }
        s.note("Sold \(Figures.percentPoints(points, decimals: 0)) of \(co.name) to \(buyer) in Marketplace for \(fc.currency(co.countryCode, s).amount(price)).", tone: "good", companyID: co.id)
        return true
    }

    public struct ShareSettlement: Equatable, Sendable {
        public var points: Double
        public var gain: Double
    }

    @discardableResult
    public static func settleServerShare(_ s: inout GameState, companyID: Int, heldBy holder: String?, shares: Int, to buyer: String, price: Double, received: Double) -> ShareSettlement? {
        guard let i = s.companyIndex(companyID) else { return nil }
        let table = CapTable.table(s.companies[i])
        let moved: Int
        if let holder {
            moved = CapTable.holderSells(&s, i, holder: holder, shares: shares, to: buyer, extra: ["in": .number(price)], logged: false)
            if moved > 0 { ShareLog.add(&s, i, .youSold, name: buyer, percent: Double(moved) / Double(max(1, table.total)) * 100, amount: price) }
        } else {
            moved = CapTable.sellFromYou(&s, i, shares: shares, to: buyer, paid: price)
        }
        guard moved > 0 else { return nil }
        let co = s.companies[i]
        let points = Double(moved) / Double(max(1, table.total)) * 100
        let gain = max(0, received - max(0, co.injectedCapital) * points / 100)
        Payments.playerReceives(&s, received, label: "Marketplace sale", companyID: companyID)
        s.tax.gains += gain
        if points >= 20 { Funding.addBoardSeats(&s, i, 1) }
        return ShareSettlement(points: points, gain: gain)
    }
}
