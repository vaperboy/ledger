import Foundation
import GameCore

enum MarketStockDetail {
    static let good = "sg"
    static let quantity = "sq"
    static let unitCost = "su"
    static let week = "sw"
    static let warehouse = "sh"
    static let value = "value"
    static let country = "cc"
}

extension GameState {
    func marketLots(of owner: OwnerRef, good: GoodID, countryCode: String) -> [HoldingRecord] {
        holdings.held(by: owner, kind: .stockLot).filter {
            $0.detail[MarketStockDetail.good]?.string == good.rawValue
                && ($0.detail[MarketStockDetail.country]?.string ?? homeCountryCode) == countryCode
        }
    }

    func marketStock(of owner: OwnerRef, good: GoodID, countryCode: String) -> Int {
        Int(marketLots(of: owner, good: good, countryCode: countryCode).reduce(0) { $0 + ($1.detail[MarketStockDetail.quantity]?.double ?? 0) })
    }

    mutating func addMarketStock(owner: OwnerRef, good: GoodID, quantity: Int, unitCost: Double, countryCode: String) {
        guard quantity > 0 else { return }
        let detail: [String: JSONValue] = [
            MarketStockDetail.good: .string(good.rawValue), MarketStockDetail.quantity: .number(Double(quantity)), MarketStockDetail.unitCost: .number(unitCost),
            MarketStockDetail.week: .number(Double(week)), MarketStockDetail.warehouse: .number(0), MarketStockDetail.value: .number(Double(quantity) * unitCost),
            MarketStockDetail.country: .string(countryCode)
        ]
        addHolding(.stockLot, owner: owner, detail: detail)
    }

    @discardableResult
    mutating func takeMarketStock(owner: OwnerRef, good: GoodID, quantity: Int, countryCode: String) -> Double {
        var remaining = Double(quantity)
        var cost = 0.0
        let lots = marketLots(of: owner, good: good, countryCode: countryCode).sorted {
            ($0.detail[MarketStockDetail.week]?.int ?? 0, $0.ref.id) < ($1.detail[MarketStockDetail.week]?.int ?? 0, $1.ref.id)
        }
        for lot in lots where remaining > 0.000001 {
            let have = lot.detail[MarketStockDetail.quantity]?.double ?? 0
            let unit = lot.detail[MarketStockDetail.unitCost]?.double ?? 0
            let amount = min(have, remaining)
            remaining -= amount
            cost += amount * unit
            if have - amount > 0.000001 {
                var detail = lot.detail
                detail[MarketStockDetail.quantity] = .number(have - amount)
                detail[MarketStockDetail.value] = .number((have - amount) * unit)
                try? holdings.setDetail(lot.ref, detail)
            } else {
                _ = try? holdings.remove(lot.ref)
            }
        }
        return cost
    }
}
