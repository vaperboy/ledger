import Foundation
import GameCore
import Countries
import Employees
import Finance
import Businesses
import PlayerMarket
import Production

public enum GroupChain {
    static let key = "chn"
    static let weeksAMonth = 52.0 / 12.0

    static func linkID(_ companyID: Int, _ good: GoodID) -> String { "\(companyID):\(good.rawValue)" }

    public static func isOn(_ s: GameState, companyID: Int, good: GoodID) -> Bool {
        !(s.rest[key]?["off"].array ?? []).contains { $0.string == linkID(companyID, good) }
    }

    public static func setOn(_ s: inout GameState, companyID: Int, good: GoodID, on: Bool) {
        var off = Set((s.rest[key]?["off"].array ?? []).map(\.string))
        if on { off.remove(linkID(companyID, good)) } else { off.insert(linkID(companyID, good)) }
        var value = s.rest[key] ?? .object([:])
        value["off"] = .array(off.sorted().map { .string($0) })
        s.rest[key] = value
    }

    static func country(_ s: GameState, _ co: Company) -> String { co.countryCode.isEmpty ? s.homeCountryCode : co.countryCode }

    static func makes(_ s: GameState, _ co: Company, good: GoodID) -> Bool {
        FarmFactory.lines(s, companyID: co.id).contains { line in GoodsUse.catalogue?.recipe(line.recipeID)?.outputs.contains { $0.good == good } == true }
    }

    static func makers(_ s: GameState, good: GoodID, countryCode: String, excluding buyer: Int) -> [Company] {
        s.companies.filter { $0.id != buyer && FarmFactory.handles($0.type) && $0.status == .open && country(s, $0) == countryCode && makes(s, $0, good: good) }
    }

    static func freightClass(_ maker: Company, _ buyer: Company) -> String { maker.cityID == buyer.cityID ? "town" : "home" }

    static func freight(good: GoodID, quantity: Double, unitCost: Double, distance: String) -> Double {
        CentRounding.cents(quantity * TradeRoutes.table.freight(volume: GoodsMarket.good(good)?.volume ?? 0, price: unitCost, distance: distance))
    }

    @discardableResult
    static func pull(_ s: inout GameState, buyer: Company, good: GoodID, quantity: Double, into warehouseID: Int, asInventory: Bool) -> Double {
        guard quantity >= 1, isOn(s, companyID: buyer.id, good: good) else { return 0 }
        let code = country(s, buyer)
        let makerIDs = Set(makers(s, good: good, countryCode: code, excluding: buyer.id).map(\.id))
        guard !makerIDs.isEmpty else { return 0 }
        let free = s.stockHeld(of: good) - Double(SupplierBook.promisedOwn(s, good: good, excluding: buyer.id)) - ForwardSales.promised(s, good: good)
        var remaining = max(0, min(quantity, free)).rounded(.down)
        var moved = 0.0
        var cost = 0.0
        var carriage = 0.0
        for entry in s.playerLots(of: good, countryCode: code) where remaining >= 1 {
            let lot = entry.lot
            guard let makerID = lot.makerID, makerIDs.contains(makerID), warehouseID == GameState.yardID || entry.warehouse != warehouseID, let maker = s.company(makerID),
                  var detail = s.holdings.record(lot.assetRef)?.detail else { continue }
            let amount = min(lot.quantity, remaining)
            guard amount > 0.000001 else { continue }
            remaining -= amount
            moved += amount
            cost += amount * lot.unitCost
            carriage += freight(good: good, quantity: amount, unitCost: lot.unitCost, distance: freightClass(maker, buyer))
            if lot.quantity - amount > 0.000001 {
                s.setLotQuantity(lot, lot.quantity - amount)
                detail[MarketStockDetail.quantity] = .number(amount)
                detail[MarketStockDetail.value] = .number(amount * lot.unitCost)
                detail[MarketStockDetail.warehouse] = .number(Double(warehouseID))
                detail[MarketStockDetail.business] = .number(Double(buyer.id))
                s.addHolding(.stockLot, owner: s.playerOwner, detail: detail)
            } else {
                s.setBuildingDetail(lot.assetRef, MarketStockDetail.warehouse, .number(Double(warehouseID)))
                s.setBuildingDetail(lot.assetRef, MarketStockDetail.business, .number(Double(buyer.id)))
            }
        }
        guard moved > 0 else { return 0 }
        if carriage >= 0.01 {
            Payments.companyPays(&s, companyID: buyer.id, amount: carriage, category: "cogs", label: freightLabel)
        }
        if asInventory, let i = s.companyIndex(buyer.id) { s.companies[i].inventory += cost }
        return moved
    }

    public static let freightLabel = "Freight between your companies"

    static func deliver(_ s: inout GameState, data: GameData) {
        guard s.companies.contains(where: { FarmFactory.handles($0.type) && $0.status == .open }) else { return }
        for id in s.companies.filter({ $0.status == .open && GoodsFlow.plan($0) != nil }).map(\.id).sorted() {
            guard let co = s.company(id), FarmFactory.handles(co.type) || !SupplyOrders.byHand(co) else { continue }
            for need in s.supplierNeeds(of: co, data: data) {
                let held = s.suppliedStockQuantity(good: need.good, countryCode: country(s, co), forBusiness: co.id)
                pull(&s, buyer: co, good: need.good, quantity: (need.target - held).rounded(.up), into: GameState.yardID, asInventory: true)
            }
        }
    }
}

public enum ChainState: Equatable, Sendable {
    case flows, off, gap, outside
}

public struct ChainNeedRead: Equatable, Sendable, Identifiable {
    public var id: String { good.rawValue }
    public var good: GoodID
    public var name: String
    public var state: ChainState
    public var makerIDs: [Int]
    public var weeklyUnits: Double
    public var monthlyOutside: Double
}

public struct ChainNodeRead: Equatable, Sendable, Identifiable {
    public var id: Int
    public var name: String
    public var tradeID: String
    public var countryCode: String
    public var makes: [String]
    public var needs: [ChainNeedRead]
    public var monthlyOutside: Double { needs.reduce(0) { $0 + $1.monthlyOutside } }
}

public struct GroupChainRead: Equatable, Sendable {
    public var monthlyOutside: Double
    public var nodes: [ChainNodeRead]
    public var ends: [ChainNodeRead] {
        nodes.filter { $0.tradeID != FarmFactory.farmTradeID && $0.tradeID != FarmFactory.factoryTradeID && !$0.needs.isEmpty }
            .sorted { ($1.monthlyOutside, $0.id) < ($0.monthlyOutside, $1.id) }
    }
    public func node(_ id: Int) -> ChainNodeRead? { nodes.first { $0.id == id } }
}

public struct ChainSiteRead: Equatable, Sendable, Identifiable {
    public var id: Int
    public var companyID: Int
    public var companyName: String
}

public struct ChainDealRead: Equatable, Sendable {
    public var sellerID: String
    public var sellerName: String
    public var weeklyUnits: Int
    public var unitName: String
    public var unitPrice: Double
    public var monthlySaving: Double
}

public struct ChainGapRead: Equatable, Sendable {
    public var good: GoodID
    public var name: String
    public var buyerID: Int
    public var buyerName: String
    public var buyerTradeID: String
    public var monthlyOutside: Double
    public var recipeID: String
    public var needsFarm: Bool
    public var cost: Double
    public var monthlySaving: Double
    public var sites: [ChainSiteRead]
    public var ownInputs: [String]
    public var deal: ChainDealRead? = nil
    public var paybackMonths: Int? { monthlySaving >= 1 ? max(1, Int(saturating: (cost / monthlySaving).rounded(.up))) : nil }
}

public enum ChainCloseResult: Equatable, Sendable {
    case ok(line: Int), notEnoughCash, refused(String)
}

extension GameState {
    func chainMonthlyCapacity(good: GoodID, makers: [Company]) -> Double {
        makers.reduce(0.0) { total, co in
            total + FarmFactory.lines(self, companyID: co.id).reduce(0.0) { sum, line in
                guard let recipe = GoodsUse.catalogue?.recipe(line.recipeID), let output = recipe.outputs.first(where: { $0.good == good }) else { return sum }
                return sum + Double(FarmFactory.machineCapacity(self, line: line, recipe: recipe)) * output.quantity
            }
        }
    }

    func chainRecipe(for good: GoodID) -> ProductionRecipe? {
        GoodsUse.catalogue?.recipes.filter { recipe in !recipe.isExternal && recipe.outputs.contains { $0.good == good } }
            .min { ($0.step, $0.id) < ($1.step, $1.id) }
    }
}

public extension GameEngine {
    func groupChain() -> GroupChainRead {
        let live = state.companies.filter { $0.status == .open }.sorted { $0.id < $1.id }
        let w = World(state: state, data: data)
        var needs: [Int: [SupplierNeed]] = [:]
        var demand: [String: Double] = [:]
        for co in live {
            let list = state.supplierNeeds(of: co, data: data).filter { GoodsUse.catalogue?.good($0.good)?.kind != .service }
            needs[co.id] = list
            for need in list where GroupChain.isOn(state, companyID: co.id, good: need.good) { demand[GroupChain.country(state, co) + ":" + need.good.rawValue, default: 0] += need.weekly }
        }
        var nodes: [ChainNodeRead] = []
        for co in live {
            let code = GroupChain.country(state, co)
            let reads: [ChainNeedRead] = (needs[co.id] ?? []).map { need in
                let makers = GroupChain.makers(state, good: need.good, countryCode: code, excluding: co.id)
                let linked = GroupChain.isOn(state, companyID: co.id, good: need.good)
                let link: ChainState = !makers.isEmpty ? (linked ? .flows : .off) : (state.chainRecipe(for: need.good) != nil ? .gap : .outside)
                let contract = SupplierBook.contracts(state, companyID: co.id, good: need.good).first
                let ownSupply = contract.map { $0.isOwn || $0.sellerID.map(state.supplierIsExternal) == true } ?? false
                var share = 1.0
                if link == .flows {
                    let wanted = demand[code + ":" + need.good.rawValue] ?? need.weekly
                    share = wanted > 0 ? max(0, 1 - state.chainMonthlyCapacity(good: need.good, makers: makers) / wanted) : 0
                } else if ownSupply {
                    share = 0
                }
                let price = contract.flatMap { $0.isOwn ? nil : $0.unitPrice } ?? GoodsFlow.tradePrice(need.good, co, w)
                return ChainNeedRead(good: need.good, name: goodTitle(need.good), state: link, makerIDs: makers.map(\.id), weeklyUnits: need.weekly,
                                     monthlyOutside: jsRound(need.weekly * price * share * GroupChain.weeksAMonth))
            }
            let made = FarmFactory.handles(co.type) ? FarmFactory.lines(state, companyID: co.id).flatMap { GoodsUse.catalogue?.recipe($0.recipeID)?.outputs.map(\.good) ?? [] } : []
            var seen = Set<String>()
            nodes.append(ChainNodeRead(id: co.id, name: co.name, tradeID: co.type, countryCode: code,
                                       makes: made.filter { seen.insert($0.rawValue).inserted }.map { goodTitle($0) }, needs: reads))
        }
        return GroupChainRead(monthlyOutside: nodes.reduce(0) { $0 + $1.monthlyOutside }, nodes: nodes)
    }

    func chainGap(companyID: Int, good: GoodID) -> ChainGapRead? {
        let chain = groupChain()
        guard let node = chain.node(companyID), let need = node.needs.first(where: { $0.good == good }), need.state == .gap,
              let buyer = state.company(companyID), let recipe = state.chainRecipe(for: good), let output = recipe.outputs.first(where: { $0.good == good }),
              let catalogue = GoodsUse.catalogue else { return nil }
        let w = World(state: state, data: data)
        let code = node.countryCode
        let tradeID = recipe.isExtraction ? FarmFactory.farmTradeID : FarmFactory.factoryTradeID
        let owners = state.companies.filter { $0.type == tradeID && $0.status == .open && GroupChain.country(state, $0) == code }.sorted { $0.id < $1.id }
        let sites: [ChainSiteRead] = owners.compactMap { co in
            state.productionSites(ofBusiness: co.id).first.map { ChainSiteRead(id: $0.ref.id, companyID: co.id, companyName: co.name) }
        }
        let weekly = chain.nodes.filter { $0.countryCode == code }.flatMap(\.needs).filter { $0.good == good }.reduce(0) { $0 + $1.weeklyUnits }
        let outside = chain.nodes.filter { $0.countryCode == code }.flatMap(\.needs).filter { $0.good == good }.reduce(0) { $0 + $1.monthlyOutside }
        let perBatch = output.quantity
        let workers = Double(max(1, recipe.workers))
        let machineBatches = recipe.hoursPerBatch > 0 ? catalogue.machineHoursPerWeek / recipe.hoursPerBatch : 0
        let workerBatches = recipe.hoursPerBatch > 0 ? catalogue.workerHoursPerWeek / recipe.hoursPerBatch : 0
        let units = min(weekly, min(machineBatches, workerBatches).rounded(.down) * perBatch)
        let price = weekly > 0 ? outside / (weekly * GroupChain.weeksAMonth) : GoodsFlow.tradePrice(good, buyer, w)
        var ownInputs: [String] = []
        let inputCost = recipe.inputs.reduce(0.0) { total, input in
            let lots = state.playerLots(of: input.good, countryCode: code).filter { $0.lot.makerID != nil }
            if !GroupChain.makers(state, good: input.good, countryCode: code, excluding: 0).isEmpty { ownInputs.append(goodTitle(input.good)) }
            let held = lots.reduce(0) { $0 + $1.lot.quantity }
            let unit = held > 0 ? lots.reduce(0) { $0 + $1.lot.quantity * $1.lot.unitCost } / held : GoodsFlow.tradePrice(input.good, buyer, w)
            return total + input.quantity / perBatch * unit
        }
        let maker = owners.first ?? buyer
        let wages = workers * Wages.market(role: "operator", company: maker, state: state, data: data) * 1.14
        let carriage = GroupChain.freight(good: good, quantity: units, unitCost: inputCost, distance: GroupChain.freightClass(maker, buyer))
        let saving = (units * (price - inputCost) - carriage) * GroupChain.weeksAMonth - wages
        return ChainGapRead(good: good, name: need.name, buyerID: companyID, buyerName: node.name, buyerTradeID: node.tradeID, monthlyOutside: need.monthlyOutside,
                            recipeID: recipe.id, needsFarm: recipe.isExtraction, cost: FarmFactory.machinePrice(state, recipe.machine, countryCode: code),
                            monthlySaving: jsRound(saving), sites: sites, ownInputs: ownInputs,
                            deal: chainDeal(buyer: buyer, good: good, weekly: need.weeklyUnits, price: price))
    }

    internal func chainDeal(buyer: Company, good: GoodID, weekly: Double, price: Double) -> ChainDealRead? {
        let held = Set(SupplierBook.contracts(state, companyID: buyer.id, good: good).compactMap(\.sellerID))
        guard !SupplierBook.contracts(state, companyID: buyer.id, good: good).contains(where: \.isPlayerDeal) else { return nil }
        let offers = supplierOffers(companyID: buyer.id, good: good)
            .filter { $0.source == .otherPlayer && !$0.isFull && $0.freeCapacity > 0 && !held.contains($0.sellerID) }
        guard let best = offers.min(by: { ($0.listedPrice, $0.sellerID) < ($1.listedPrice, $1.sellerID) }) else { return nil }
        let units = min(best.weeklyOrder, best.freeCapacity)
        guard units > 0 else { return nil }
        return ChainDealRead(sellerID: best.sellerID, sellerName: best.sellerName, weeklyUnits: units,
                             unitName: GoodsUse.catalogue?.good(good)?.unit.marketName ?? "",
                             unitPrice: best.listedPrice,
                             monthlySaving: jsRound(min(weekly, Double(units)) * (price - best.listedPrice) * GroupChain.weeksAMonth))
    }

    mutating func closeChainGap(recipeID: String, site: ChainSiteRead) -> ChainCloseResult {
        guard let recipe = GoodsUse.catalogue?.recipe(recipeID), let company = state.company(site.companyID) else { return .refused("That line cannot be added.") }
        let price = FarmFactory.machinePrice(state, recipe.machine, countryCode: GroupChain.country(state, company))
        let ref = AssetRef(kind: .building, id: site.id)
        if let line = FarmFactory.lines(state, companyID: site.companyID).first(where: { $0.recipeID == recipeID }) { return .ok(line: line.id) }
        guard state.cash >= price else { return .notEnoughCash }
        switch startProductionLine(building: ref, recipeID: recipeID) {
        case .failure(let why):
            return .refused(why.message)
        case .success(let line):
            if state.machineCount(inLine: line) == 0 { _ = buyProductionMachine(line: line, kind: recipe.machine) }
            return .ok(line: line)
        }
    }

    mutating func setChainLink(companyID: Int, good: GoodID, on: Bool) {
        update { s, _, _ in GroupChain.setOn(&s, companyID: companyID, good: good, on: on) }
    }
}
