import Foundation
import GameCore
import Businesses
import Countries
import Finance
import Production
import PlayerMarket

extension GameState {
    func saleLots(of good: GoodID, countryCode: String? = nil, building: AssetRef? = nil) -> [(lot: StockLot, warehouse: Int)] {
        playerLots(of: good, countryCode: countryCode).filter { building == nil || $0.warehouse == building?.id }
    }

    func sellableUnits(of good: GoodID, countryCode: String? = nil, building: AssetRef? = nil) -> Double {
        let free = saleLots(of: good, countryCode: countryCode, building: building).reduce(0) { $0 + $1.lot.quantity }
        let asked = TradeRoutes.reserved(self, good, from: countryCode, building: building?.id)
        return max(0, min(free, stockHeld(of: good) - Double(SupplierBook.promisedOwn(self, good: good)) - ForwardSales.promised(self, good: good)) - asked)
    }

    mutating func sellOnMarket(good: GoodID, quantity: Double, countryCode: String, building: AssetRef? = nil, data: GameData, automatic: Bool = false) -> (units: Double, revenue: Double) {
        let amount = min(quantity, sellableUnits(of: good, countryCode: countryCode, building: building),
                         GoodsMarket.demandLeft(self, good, countryCode: countryCode, countries: data.countries))
        guard amount > 0.000001, let list = MarketCatalog(state: self, data: data).listPrice(good, countryCode: countryCode) else { return (0, 0) }
        let price = GoodsMarket.price(self, good, countryCode: countryCode, listPrice: list)
        var remaining = amount
        var cost = 0.0
        var made: [Int: MadeSales] = [:]
        for entry in saleLots(of: good, countryCode: countryCode, building: building) where remaining > 0.000001 {
            let lot = entry.lot
            let taken = takeLot(lot, up: remaining)
            remaining -= taken
            cost += taken * lot.unitCost
            if let maker = lot.makerID, company(maker) != nil {
                var part = made[maker] ?? MadeSales()
                part.units += taken
                part.revenue += taken * price
                part.cost += taken * lot.unitCost
                made[maker] = part
            }
        }
        let units = amount - max(0, remaining)
        let revenue = CentRounding.cents(units * price)
        creditSale(revenue: revenue, cost: cost, made: made, label: "Goods sold on the market", subsidised: true, data: data)
        GoodsMarket.sold(&self, good, countryCode, units: units)
        GoodsMarket.recordSale(&self, good, countryCode, units: units, revenue: revenue, cost: cost, automatic: automatic)
        return (units, revenue)
    }

    mutating func takeLot(_ lot: StockLot, up wanted: Double) -> Double {
        let taken = min(lot.quantity, wanted)
        if lot.quantity - taken > 0.000001 {
            setLotQuantity(lot, lot.quantity - taken)
        } else {
            _ = try? holdings.remove(lot.assetRef)
        }
        return taken
    }

    mutating func creditSale(revenue: Double, cost: Double, made: [Int: MadeSales], label: String, subsidised: Bool, data: GameData) {
        var own = MadeSales()
        for (maker, part) in made.sorted(by: { $0.key < $1.key }) {
            let paid = subsidised ? jsRound(part.revenue) : CentRounding.cents(part.revenue)
            Payments.companyReceives(&self, companyID: maker, amount: paid, category: "rev", label: label)
            Payments.book(&self, companyID: maker, category: "cogs", amount: jsRound(part.cost))
            FarmFactory.noteSale(&self, companyID: maker, units: part.units, revenue: paid, cost: jsRound(part.cost))
            if subsidised, let co = company(maker), let subsidy = data.catalog[co.type]?.trait("subsidy") {
                Payments.companyReceives(&self, companyID: maker, amount: paid * subsidy, category: "rev", label: "Agricultural support")
            }
            own.revenue += part.revenue
            own.cost += part.cost
        }
        let other = CentRounding.cents(revenue - own.revenue)
        if other > 0 { Payments.playerReceives(&self, other, label: label) }
        books.add("rev", max(0, other))
        books.add("cogs", max(0, cost - own.cost))
    }

    mutating func runAutoSell(data: GameData) {
        GoodsMarket.newSalesWeek(&self)
        for good in GoodsMarket.autoSellGoods(self).sorted(by: { $0.rawValue < $1.rawValue }) {
            let countries = Set(playerLots(of: good).compactMap(\.lot.countryCode)).sorted()
            for code in countries {
                let available = sellableUnits(of: good, countryCode: code)
                guard available > 0.000001, let list = MarketCatalog(state: self, data: data).listPrice(good, countryCode: code),
                      CentRounding.cents(GoodsMarket.price(self, good, countryCode: code, listPrice: list)) >= GoodsMarket.autoSellFloor(self, good) else { continue }
                GoodsMarket.offered(&self, good, code, units: available)
                _ = sellOnMarket(good: good, quantity: available, countryCode: code, data: data, automatic: true)
            }
        }
    }
}

public extension GameEngine {
    var autoSellGoods: Set<GoodID> { GoodsMarket.autoSellGoods(state) }

    mutating func setAutoSell(_ good: GoodID, on: Bool) {
        update { s, _, _ in GoodsMarket.setAutoSell(&s, good, on: on) }
    }

    mutating func setAutoSellFloor(_ good: GoodID, price: Double) {
        update { s, _, _ in GoodsMarket.setAutoSellFloor(&s, good, price: price) }
    }

    @discardableResult
    mutating func sellAtMarket(good: GoodID, quantity: Double? = nil, building: AssetRef? = nil, countryCode: String? = nil) -> Result<Double, BuildRefusal> {
        guard GoodsMarket.priceClass(of: good) != nil else { return .failure(.unknownGood) }
        if let building, state.storageBuilding(building) == nil { return .failure(.notAStorageBuilding) }
        var result: Result<Double, BuildRefusal> = .failure(.notEnoughStock)
        update { s, data, _ in
            let code = countryCode ?? building.flatMap { s.storageBuilding($0)?.plot.country } ?? s.homeCountryCode
            let available = s.sellableUnits(of: good, countryCode: code, building: building)
            let wanted = min(quantity ?? available, available)
            guard wanted > 0.000001 else { return }
            GoodsMarket.offered(&s, good, code, units: wanted)
            let sale = s.sellOnMarket(good: good, quantity: wanted, countryCode: code, building: building, data: data, automatic: false)
            result = sale.units > 0 ? .success(sale.revenue) : .failure(.marketFull)
        }
        return result
    }
}
