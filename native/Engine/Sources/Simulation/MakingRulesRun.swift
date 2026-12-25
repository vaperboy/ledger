import Foundation
import GameCore
import Countries
import Finance
import Businesses
import Production

extension GameState {
    mutating func settleForwardSales(data: GameData) {
        for co in liveCompanies {
            for order in ForwardSales.orders(co) where order.dueWeek <= week {
                deliver(order, companyID: co.id, data: data)
                ForwardSales.close(&self, companyID: co.id, orderID: order.id)
            }
        }
    }

    private mutating func deliver(_ order: ForwardSales.Order, companyID: Int, data: GameData) {
        var remaining = order.units
        var cost = 0.0
        for entry in playerLots(of: order.good, countryCode: order.countryCode) where remaining > 0.000001 {
            let lot = entry.lot
            let taken = min(lot.quantity, remaining)
            remaining -= taken
            cost += taken * lot.unitCost
            if lot.quantity - taken > 0.000001 { setLotQuantity(lot, lot.quantity - taken) } else { _ = try? holdings.remove(lot.assetRef) }
        }
        let units = order.units - max(0, remaining)
        if units > 0.000001 {
            let paid = jsRound(units * order.price)
            Payments.companyReceives(&self, companyID: companyID, amount: paid, category: "rev", label: "Goods sold ahead")
            Payments.book(&self, companyID: companyID, category: "cogs", amount: jsRound(cost))
            FarmFactory.noteSale(&self, companyID: companyID, units: units, revenue: paid, cost: jsRound(cost))
            if let co = company(companyID), let subsidy = data.catalog[co.type]?.trait("subsidy") {
                Payments.companyReceives(&self, companyID: companyID, amount: paid * subsidy, category: "rev", label: "Agricultural support")
            }
            GoodsMarket.sold(&self, order.good, order.countryCode, units: units)
        }
        if remaining > 0.5 {
            Payments.companyPays(&self, companyID: companyID, amount: remaining * order.price * ForwardSales.shortFine, category: "fine", label: "Short delivery: \(order.buyer)")
            note("\(order.buyer) got less than agreed. A fine was charged.", tone: "bad", companyID: companyID)
        } else {
            note("\(order.buyer) received its order.", tone: "good", companyID: companyID)
        }
    }
}

public struct SupplyContractRead: Equatable, Sendable {
    public var companyID: Int
    public var buyers: [String]
    public var good: GoodID
    public var mostUnits: Double
    public var marketPrice: Double
}

public enum SupplyContractRefusal: Error, Equatable, Sendable {
    case notOpen
    case alreadyRunning
    case tooMuch(Double)
    case priceTooHigh(Double)
    case weeks

    public var message: String {
        switch self {
        case .notOpen: return "This line has no open business behind it."
        case .alreadyRunning: return "You already have a contract for this product. Finish it first."
        case .tooMuch(let most): return "The line makes at most \(Int(most)) a week."
        case .priceTooHigh: return "The buyer will not pay that much for this long."
        case .weeks: return "A contract runs from 2 to 12 weeks."
        }
    }
}

public struct FieldRead: Equatable, Sendable {
    public var name: String
    public var soil: Double
    public var restingWeeksLeft: Int?
    public var weatherKind: String
    public var weatherFactor: Double
    public var harvestInDays: Int
}

public extension GameEngine {
    func field(line lineID: Int) -> FieldRead? {
        let rules = BuildRules(state: state, data: data)
        guard let record = state.productionLine(lineID), let recipe = rules.production.recipe(record.recipeID), recipe.isExtraction,
              let code = state.storageCountry(record.buildingRef) else { return nil }
        let soil = FieldRules.soil(state, lineID: lineID)
        let weather = FieldRules.weather(state, countryCode: code, data: data)
        let owner = state.businessUsing(record.buildingRef)
        let mates: [Int] = owner.map { FarmFactory.lines(state, companyID: $0).map(\.id) } ?? []
        let position = mates.firstIndex(of: lineID) ?? state.productionLines.filter { $0.building == record.building }.map(\.id).sorted().firstIndex(of: lineID) ?? 0
        return FieldRead(name: FieldRules.name(seed: state.seed, position: position), soil: soil.quality,
                         restingWeeksLeft: soil.restedWeeks.map { max(1, FieldRules.restWeeks - $0) },
                         weatherKind: weather.kind, weatherFactor: weather.factor, harvestInDays: FieldRules.harvestDays(week: state.week, day: state.day) { recipe.yieldFactor(in: $0) })
    }

    mutating func setFieldResting(line lineID: Int, resting: Bool) {
        update { s, _, _ in
            guard s.productionLine(lineID) != nil else { return }
            FieldRules.setResting(&s, lineID: lineID, resting: resting)
        }
    }

    func supplyContractOffer(line lineID: Int) -> SupplyContractRead? {
        guard let factory = factoryLine(lineID), let record = state.productionLine(lineID), let owner = state.businessUsing(record.buildingRef),
              let co = state.company(owner), co.status == .open, factory.weeklyOutput >= 1, factory.price > 0,
              !ForwardSales.orders(co).contains(where: { $0.good == factory.good }) else { return nil }
        return SupplyContractRead(companyID: owner, buyers: ForwardSales.contractBuyers(state, companyID: owner, good: factory.good, data: data),
                                  good: factory.good, mostUnits: factory.weeklyOutput.rounded(.down), marketPrice: factory.price)
    }

    @discardableResult
    mutating func offerSupplyContract(line lineID: Int, buyer: String, units: Double, price: Double, weeks: Int) -> Result<Void, SupplyContractRefusal> {
        guard let offer = supplyContractOffer(line: lineID), let factory = factoryLine(lineID), offer.buyers.contains(buyer) else {
            return .failure(supplyContractRefusal(line: lineID))
        }
        guard ForwardSales.contractWeeks.contains(weeks) else { return .failure(.weeks) }
        guard units >= 1, units <= offer.mostUnits else { return .failure(.tooMuch(offer.mostUnits)) }
        let most = ForwardSales.highestPrice(marketPrice: offer.marketPrice, weeks: weeks)
        guard price > 0, price <= most else { return .failure(.priceTooHigh(most)) }
        var done = false
        update { s, _, _ in
            done = ForwardSales.agreeContract(&s, companyID: offer.companyID, buyer: buyer, good: offer.good, units: units.rounded(.down), price: price, weeks: weeks,
                                              countryCode: factory.countryCode)
        }
        return done ? .success(()) : .failure(.notOpen)
    }

    private func supplyContractRefusal(line lineID: Int) -> SupplyContractRefusal {
        guard let factory = factoryLine(lineID), let record = state.productionLine(lineID), let owner = state.businessUsing(record.buildingRef),
              let co = state.company(owner), ForwardSales.orders(co).contains(where: { $0.good == factory.good }) else { return .notOpen }
        return .alreadyRunning
    }

    func nightShift(line lineID: Int) -> Bool { NightShift.isOn(state, lineID: lineID) }

    mutating func setNightShift(line lineID: Int, on: Bool) {
        update { s, _, _ in
            guard s.productionLine(lineID) != nil else { return }
            NightShift.set(&s, lineID: lineID, on: on)
        }
    }

    func forwardOrders(companyID: Int) -> [ForwardSales.Order] {
        state.company(companyID).map(ForwardSales.orders) ?? []
    }

    func forwardOffer(line lineID: Int) -> ForwardSales.Offer? {
        guard let factory = factoryLine(lineID), let record = state.productionLine(lineID),
              let owner = state.businessUsing(record.buildingRef) else { return nil }
        return ForwardSales.offer(state, companyID: owner, good: factory.good, weeklyOutput: factory.weeklyOutput, marketPrice: factory.price, data: data)
    }

    @discardableResult
    mutating func agreeForwardSale(line lineID: Int) -> Bool {
        guard let offer = forwardOffer(line: lineID), let factory = factoryLine(lineID), let record = state.productionLine(lineID) else { return false }
        var done = false
        update { s, _, _ in
            guard let owner = s.businessUsing(record.buildingRef) else { return }
            done = ForwardSales.agree(&s, companyID: owner, offer: offer, countryCode: factory.countryCode)
        }
        return done
    }
}
