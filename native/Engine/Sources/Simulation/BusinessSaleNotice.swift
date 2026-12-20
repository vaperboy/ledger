import Foundation
import GameCore
import Countries
import Finance
import Businesses
import Events
import PlayerMarket

enum BusinessSaleNotice {
    static func sellerGain(_ s: GameState, _ co: Company, received: Double, percent: Double?, data: GameData) -> Double {
        if let percent { return max(0, received - max(0, co.injectedCapital) * percent / 100) }
        return max(0, received - CompanySale.loansNotTakenOver(s, co, data: data) - max(0, co.injectedCapital) * co.ownership / 100)
    }

    static func postSale(_ s: inout GameState, companyID: Int, name: String, buyer: String, percent: Double?, price: Double, fee: Double, gain: Double, received: Double,
                         buyerTransferTax: Double, context fc: FinanceContext) {
        let country = fc.homeCountry(s)
        let cur = fc.homeCurrency(s)
        let tax = Taxes.capitalGainsTax(gain, in: country)
        let what = percent.map { "\(Figures.percentPoints($0, decimals: 0)) of \(name)" } ?? name
        var lines: [String] = [
            "Sold for \(cur.amount(price)) to \(buyer).",
            "Marketplace fee (\(Figures.percent(SaleFee.rate, decimals: 0))): \(cur.amount(fee)).",
            "Capital gains tax on a profit of \(cur.amount(gain)) at \(Figures.percent(country.capitalGainsTax, decimals: 0)): \(cur.amount(tax)), charged with your yearly tax.",
            "Paid to you: \(cur.amount(received)).",
        ]
        if buyerTransferTax > 0 { lines.append("The buyer paid a transfer tax of \(cur.amount(buyerTransferTax)) on top.") }
        s.addMessage(from: "Marketplace", title: "Sold \(what)", body: lines.joined(separator: " "), companyID: companyID, tone: "good")
    }

    static func postPurchase(_ s: inout GameState, name: String, seller: String, percent: Double?, price: Double, transferTax: Double, context fc: FinanceContext) {
        let cur = fc.homeCurrency(s)
        let what = percent.map { "\(Figures.percentPoints($0, decimals: 0)) of \(name)" } ?? name
        let rate = price > 0 ? transferTax / price : 0
        let lines: [String] = [
            "Bought \(what) from \(seller) for \(cur.amount(price)).",
            "Transfer tax (\(Figures.percent(rate, decimals: 0))): \(cur.amount(transferTax)).",
            "Total paid: \(cur.amount(price + transferTax)).",
        ]
        s.addMessage(from: "Marketplace", title: "Bought \(what)", body: lines.joined(separator: " "), tone: "good")
    }
}
