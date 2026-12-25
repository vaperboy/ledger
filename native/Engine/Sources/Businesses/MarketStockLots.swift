import Foundation
import GameCore

public enum MarketStockDetail {
    public static let good = "sg"
    public static let quantity = "sq"
    public static let unitCost = "su"
    public static let week = "sw"
    public static let warehouse = "sh"
    public static let value = "value"
    public static let country = "cc"
    public static let business = "bid"
    public static let maker = "mk"
}

public struct GoodsTaken: Equatable, Sendable {
    public var quantity: Double
    public var cost: Double
}

extension GameState {
    public func marketLots(of owner: OwnerRef, good: GoodID, countryCode: String, forBusiness businessID: Int? = nil) -> [HoldingRecord] {
        holdings.held(by: owner, kind: .stockLot).filter {
            $0.detail[MarketStockDetail.good]?.string == good.rawValue
                && ($0.detail[MarketStockDetail.country]?.string ?? homeCountryCode) == countryCode
                && lotServes($0, businessID: businessID)
        }
    }

    func lotServes(_ lot: HoldingRecord, businessID: Int?) -> Bool {
        guard let businessID, let tag = lot.detail[MarketStockDetail.business]?.int else { return true }
        return tag == businessID || company(tag)?.status.isLive != true
    }

    func stockCountedInCompanies(_ records: [HoldingRecord]) -> Double {
        var tagged: [Int: Double] = [:]
        for lot in records where lot.ref.kind == .stockLot {
            guard let id = lot.detail[MarketStockDetail.business]?.int else { continue }
            tagged[id, default: 0] += lot.detail[MarketStockDetail.value]?.double ?? 0
        }
        return companies.filter { $0.status.isLive }.reduce(0) { $0 + min(max(0, $1.inventory), tagged[$1.id] ?? 0) }
    }

    public mutating func removeMarketStock(ofBusiness businessID: Int) {
        for lot in holdings.held(by: playerOwner, kind: .stockLot) where lot.detail[MarketStockDetail.business]?.int == businessID {
            _ = try? holdings.remove(lot.ref)
        }
    }

    public func marketStockQuantity(of owner: OwnerRef, good: GoodID, countryCode: String, forBusiness businessID: Int? = nil) -> Double {
        marketLots(of: owner, good: good, countryCode: countryCode, forBusiness: businessID).reduce(0) { $0 + ($1.detail[MarketStockDetail.quantity]?.double ?? 0) }
    }

    public func suppliedStockQuantity(good: GoodID, countryCode: String, forBusiness businessID: Int) -> Double {
        holdings.held(by: playerOwner, kind: .stockLot).filter {
            $0.detail[MarketStockDetail.good]?.string == good.rawValue
                && ($0.detail[MarketStockDetail.country]?.string ?? homeCountryCode) == countryCode
                && $0.detail[MarketStockDetail.business]?.int == businessID
        }.reduce(0) { $0 + ($1.detail[MarketStockDetail.quantity]?.double ?? 0) }
    }

    public func marketStock(of owner: OwnerRef, good: GoodID, countryCode: String) -> Int {
        Int(marketStockQuantity(of: owner, good: good, countryCode: countryCode))
    }

    public mutating func addMarketStock(owner: OwnerRef, good: GoodID, quantity: Int, unitCost: Double, countryCode: String, forBusiness businessID: Int? = nil) {
        guard quantity > 0 else { return }
        var detail: [String: JSONValue] = [
            MarketStockDetail.good: .string(good.rawValue), MarketStockDetail.quantity: .number(Double(quantity)), MarketStockDetail.unitCost: .number(unitCost),
            MarketStockDetail.week: .number(Double(week)), MarketStockDetail.warehouse: .number(0), MarketStockDetail.value: .number(Double(quantity) * unitCost),
            MarketStockDetail.country: .string(countryCode)
        ]
        if let businessID { detail[MarketStockDetail.business] = .number(Double(businessID)) }
        addHolding(.stockLot, owner: owner, detail: detail)
    }

    @discardableResult
    public mutating func takeMarketStock(owner: OwnerRef, good: GoodID, quantity: Int, countryCode: String) -> Double {
        takeMarketGoods(owner: owner, good: good, quantity: Double(quantity), countryCode: countryCode).cost
    }

    @discardableResult
    public mutating func takeMarketGoods(owner: OwnerRef, good: GoodID, quantity: Double, countryCode: String, forBusiness businessID: Int? = nil) -> GoodsTaken {
        var remaining = quantity
        var cost = 0.0
        let lots = marketLots(of: owner, good: good, countryCode: countryCode, forBusiness: businessID).sorted {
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
        return GoodsTaken(quantity: quantity - max(0, remaining), cost: cost)
    }
}
