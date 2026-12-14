import XCTest
import GameCore
import Production
import Finance
@testable import Businesses
@testable import Simulation

final class EconomyCircleTests: XCTestCase {
    let catalogue = try! ProductionCatalogue.bundled()

    func good(_ id: String) -> GoodID { GoodID(rawValue: id) }

    func buyers(of id: String) -> Set<String> {
        var out = Set(GoodsUse.tradeIDs.filter { GoodsUse.plan($0)?.weights.contains { $0.good == good(id) } == true })
        for trade in OverheadShape.tradeIDs where OverheadShape.lines(trade).contains(where: { $0.good == good(id) }) { out.insert(trade) }
        return out
    }

    func testEveryWeightIsAKnownGoodAndAddsToOne() {
        for trade in GoodsUse.tradeIDs {
            let plan = GoodsUse.plan(trade)!
            XCTAssertEqual(plan.weights.reduce(0) { $0 + $1.weight }, 1, accuracy: 0.002, trade)
            for w in plan.weights { XCTAssertNotNil(catalogue.good(w.good), "\(trade) buys \(w.good.rawValue)") }
        }
        for trade in OverheadShape.tradeIDs {
            for line in OverheadShape.lines(trade) { XCTAssertNotNil(catalogue.good(line.good), "\(trade) buys \(line.good.rawValue)") }
            XCTAssertGreaterThanOrEqual(OverheadShape.flatShare(trade), 0, trade)
        }
    }

    func testBuildingTradesBuyMaterials() {
        for trade in ["construction", "electrician", "plumber", "event", "handy", "hardware"] {
            XCTAssertNotNil(GoodsUse.plan(trade), trade)
        }
        for material in ["cement", "bricks", "steel", "timber", "glass", "windows", "wiring", "pipes"] {
            XCTAssertTrue(buyers(of: material).contains("construction"), material)
        }
        XCTAssertTrue(buyers(of: "windows").isSuperset(of: ["construction", "handy", "hardware"]))
        XCTAssertTrue(buyers(of: "wiring").contains("electrician"))
        XCTAssertTrue(buyers(of: "pipes").contains("plumber"))
        let hardware = Set(GoodsUse.plan("hardware")!.weights.map(\.good.rawValue))
        XCTAssertFalse(hardware.contains("fabric"))
        XCTAssertFalse(hardware.contains("clothes"))
    }

    func testFuelIsBoughtByFleetsAndStations() {
        for trade in ["taxi", "courier", "trucking", "shipping", "airline", "drivsk", "fuelstation"] {
            XCTAssertTrue(buyers(of: "fuel").contains(trade), trade)
        }
    }

    func testFoodChainBuysFishAndMeat() {
        for trade in ["restaurant", "cafe", "hotel", "grocery", "foodtruck"] {
            XCTAssertTrue(buyers(of: "meat").contains(trade), trade)
            XCTAssertTrue(buyers(of: "salmon").contains(trade), trade)
        }
    }

    func testCareTradesBuyRealSuppliesNotOliveOil() {
        for trade in ["barber", "dental", "physio", "cleaning", "laundry", "carclean"] {
            let weights = Set(GoodsUse.plan(trade)!.weights.map(\.good.rawValue))
            XCTAssertTrue(weights.contains("soap"), trade)
            XCTAssertFalse(weights.contains("oliveOil"), trade)
        }
        XCTAssertTrue(buyers(of: "medsupplies").isSuperset(of: ["dental", "physio"]))
    }

    func testPaperFixesTheStandIns() {
        for trade in ["photo", "tutor", "webshop", "wh3pl", "gym"] { XCTAssertTrue(buyers(of: "paper").contains(trade), trade) }
        for trade in ["photo", "tutor", "wh3pl"] {
            XCTAssertFalse(Set(GoodsUse.plan(trade)!.weights.map(\.good.rawValue)).contains("fabric"), trade)
        }
    }

    func testEveryCompanyBuysPowerExceptThePowerProducer() {
        XCTAssertTrue(buyers(of: "power").contains("bakery"))
        XCTAssertTrue(buyers(of: "power").contains("factory"))
        XCTAssertFalse(buyers(of: "power").contains("power"))
        XCTAssertFalse(buyers(of: "legal").contains("law"))
        XCTAssertTrue(buyers(of: "legal").contains("restaurant"))
        XCTAssertTrue(buyers(of: "guards").contains("casino"))
        XCTAssertTrue(buyers(of: "tempstaff").contains("hotel"))
    }

    func testExternalRecipesStayOffPlayerProductionLines() {
        let external = catalogue.recipes.filter(\.isExternal)
        XCTAssertGreaterThanOrEqual(external.count, 8)
        for recipe in external { XCTAssertFalse(recipe.isExtraction, recipe.id) }
        for service in ["legal", "accounting", "marketing", "tempstaff", "guards", "power"] {
            XCTAssertEqual(catalogue.good(good(service))?.kind, .service, service)
            XCTAssertEqual(catalogue.recipes(producing: good(service)).count, 1, service)
        }
    }

    func testEveryGoodHasAMakerAndABuyerOrRecipeUse() {
        let recipeInputs = Set(catalogue.recipes.flatMap { $0.inputs.map(\.good.rawValue) })
        let fleetBought = Set(FleetGoods.table.values.flatMap { $0.values })
        for g in catalogue.goods {
            XCTAssertFalse(catalogue.recipes(producing: g.id).isEmpty, "\(g.id.rawValue) has no maker")
            if fleetBought.contains(g.id.rawValue) { continue }
            let used = recipeInputs.contains(g.id.rawValue) || !buyers(of: g.id.rawValue).isEmpty
            XCTAssertTrue(used, "\(g.id.rawValue) has no buyer")
        }
    }

    func testMissingStockIsBoughtOnTheOpenMarketAtFiftyPercentMore() throws {
        var (e, id) = try start("barber")
        var unit = 0.0
        var used = GoodsFlow.Used()
        e.update { s, d, _ in
            let w = World(state: s, data: d)
            let i = s.companyIndex(id)!
            unit = GoodsUse.unitPrice(self.good("legal"), s.companies[i], w)
            used = GoodsFlow.consumeLine(&s, companyIndex: i, good: self.good("legal"), valueAtReference: unit * 10, w)
        }
        XCTAssertEqual(used.stock, 0, accuracy: 0.0001)
        XCTAssertEqual(used.open, unit * 10 * 1.5, accuracy: 0.01)
    }

    func testPowerIsBoughtAtTheMarketPriceWithNoSurcharge() throws {
        var (e, id) = try start("barber")
        var unit = 0.0
        var factor = 1.0
        var used = GoodsFlow.Used()
        e.update { s, d, _ in
            let w = World(state: s, data: d)
            let i = s.companyIndex(id)!
            unit = GoodsUse.unitPrice(OverheadShape.powerGood, s.companies[i], w)
            factor = EnergyMarket.costFactor(s)
            used = GoodsFlow.consumeLine(&s, companyIndex: i, good: OverheadShape.powerGood, valueAtReference: unit * 10, priceFactor: factor, w)
        }
        XCTAssertEqual(used.stock, 0, accuracy: 0.0001)
        XCTAssertEqual(used.open, unit * 10 * factor, accuracy: 0.01)
    }

    func testPowerIsNotASupplierGood() throws {
        let (e, id) = try start("cons")
        let goods = Set(e.supplierGoods(companyID: id).map(\.good.rawValue))
        XCTAssertFalse(goods.contains("power"))
        XCTAssertTrue(goods.contains("legal"))
    }

    func testStockCoversNeedBeforeTheOpenMarket() throws {
        var (e, id) = try start("barber")
        var unit = 0.0
        var used = GoodsFlow.Used()
        e.update { s, d, _ in
            let w = World(state: s, data: d)
            let i = s.companyIndex(id)!
            let co = s.companies[i]
            unit = GoodsUse.unitPrice(self.good("legal"), co, w)
            s.addMarketStock(owner: s.playerOwner, good: self.good("legal"), quantity: 6, unitCost: unit * 0.8, countryCode: co.countryCode)
            used = GoodsFlow.consumeLine(&s, companyIndex: i, good: self.good("legal"), valueAtReference: unit * 10, w)
        }
        XCTAssertEqual(used.stock, 6 * unit * 0.8, accuracy: 0.01)
        XCTAssertEqual(used.open, 4 * unit * 1.5, accuracy: 0.01)
    }

    func testWeeklyUnitsListPowerAndServicesForAnOfficeTrade() throws {
        let (e, id) = try start("cons")
        let co = try XCTUnwrap(e.state.company(id))
        let bd = try XCTUnwrap(e.data.catalog[co.type])
        let w = World(state: e.state, data: e.data)
        let goods = Set(GoodsFlow.weeklyUnits(co, bd, w).map(\.good.rawValue))
        XCTAssertTrue(goods.isSuperset(of: ["power", "legal", "accounting", "marketing"]))
        XCTAssertTrue(GoodsFlow.uses(co, good: good("legal")))
    }

    func testOpenMarketMarkupMatchesTheFiller() {
        XCTAssertEqual(GoodsFlow.openMarketMarkup, 1.5)
    }

    private func start(_ trade: String, seed: Int = 7) throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: seed)
        e.update { s, _, _ in Ledger.move(&s, 20_000_000_000, why: "Test funds") }
        guard case .success(let id) = e.startCompany(tradeID: trade, cityID: e.state.player.cityID) else { throw NSError(domain: "EconomyCircleTests", code: 1) }
        _ = e.quickSetup(companyID: id)
        _ = e.openCompany(companyID: id)
        var n = 0
        while e.state.company(id)?.status != .open && n < 120 { _ = e.nextDay(); n += 1 }
        return (e, id)
    }

    private func play(_ trade: String, weeks: Int, seed: Int = 7) throws -> (GameEngine, Int) {
        var (e, id) = try start(trade, seed: seed)
        for _ in 0..<(weeks * 7) { _ = e.nextDay() }
        return (e, id)
    }

    func testTradesWithOnlyFlatCostsNowUseGoods() throws {
        for trade in ["construction", "electrician", "plumber", "taxi", "courier", "trucking", "fuelstation", "restaurant", "barber"] {
            let (e, id) = try play(trade, weeks: trade == "construction" ? 30 : 8)
            let co = try XCTUnwrap(e.state.company(id), trade)
            XCTAssertGreaterThan(GoodsFlow.weeklyValue(co), 0, "\(trade) never bought its goods")
        }
    }

    func testDealerCostFollowsTheVehicleSupply() throws {
        var (e, id) = try start("cardealer")
        var none = 0.0
        var supplied = 0.0
        e.update { s, d, _ in
            let w = World(state: s, data: d)
            let co = s.company(id)!
            none = GoodsFlow.supplyFactor(s, co, good: self.good("car"), w)
            let unit = GoodsUse.unitPrice(self.good("car"), co, w)
            s.addMarketStock(owner: s.playerOwner, good: self.good("car"), quantity: 2, unitCost: unit * 0.9, countryCode: co.countryCode)
            supplied = GoodsFlow.supplyFactor(s, co, good: self.good("car"), w)
        }
        XCTAssertEqual(none, 1.5, accuracy: 0.0001)
        XCTAssertEqual(supplied, 0.9, accuracy: 0.0001)
    }

    func testServiceFirmsOfferSpareCapacityOnlyToBusinesses() throws {
        let (e, id) = try play("law", weeks: 6)
        let co = try XCTUnwrap(e.state.company(id))
        let bd = try XCTUnwrap(e.data.catalog[co.type])
        let w = World(state: e.state, data: e.data)
        let offer = ExternalSupply.offer(e.state, co, bd, w)
        XCTAssertEqual(offer?.good, good("legal"))
        XCTAssertLessThanOrEqual(offer?.unitsPerWeek ?? 0, max(0, co.lastWeek.capacity - co.lastWeek.units))
        XCTAssertEqual(ExternalSupply.sellerTrades(of: good("power")), ["power"])
        XCTAssertEqual(ExternalSupply.sellerTrades(of: good("fuel")), ["oilgas"])
        XCTAssertEqual(ExternalSupply.good(of: "salmon"), good("salmon"))
    }

    func testFleetVehiclesComeFromFactoryGoods() {
        XCTAssertEqual(FleetGoods.good(tradeID: "taxi", equipmentID: "car"), good("car"))
        XCTAssertEqual(FleetGoods.good(tradeID: "carrental", equipmentID: "cars"), good("car"))
        XCTAssertEqual(FleetGoods.good(tradeID: "carrental", equipmentID: "vans"), good("van"))
        XCTAssertEqual(FleetGoods.good(tradeID: "courier", equipmentID: "van"), good("van"))
        XCTAssertEqual(FleetGoods.good(tradeID: "trucking", equipmentID: "truck"), good("truck"))
        XCTAssertNil(FleetGoods.good(tradeID: "taxi", equipmentID: "mdt"))
    }

    private func buyTaxiCar(stockQuantity: Int) throws -> (cash: Double, vehicles: Int, stockLeft: Double, price: Double) {
        var (e, id) = try start("taxi")
        var before = 0.0, after = 0.0, vehicles = 0, left = 0.0, price = 0.0
        e.update { s, d, _ in
            let co = s.company(id)!
            let w = World(state: s, data: d)
            let unit = GoodsUse.unitPrice(self.good("car"), co, w)
            if stockQuantity > 0 { s.addMarketStock(owner: s.playerOwner, good: self.good("car"), quantity: stockQuantity, unitCost: unit, countryCode: co.countryCode, forBusiness: id) }
            let had = s.vehicles(of: id).count
            before = s.cash
            XCTAssertTrue(CompanySetup.buyEquipment(&s, companyID: id, equipmentID: "car", quantity: 1, data: d))
            after = s.cash
            vehicles = s.vehicles(of: id).count - had
            price = s.vehicles(of: id).last?["cost"].double ?? 0
            left = GoodsFlow.stockOnHand(s, s.company(id)!, good: self.good("car"))
        }
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
        return (before - after, vehicles, left, price)
    }

    func testFleetCarUsesSupplierStockBeforeCash() throws {
        let none = try buyTaxiCar(stockQuantity: 0)
        let stocked = try buyTaxiCar(stockQuantity: 5)
        XCTAssertEqual(none.vehicles, 1)
        XCTAssertEqual(stocked.vehicles, 1)
        XCTAssertEqual(stocked.cash, 0, accuracy: 1)
        XCTAssertLessThan(stocked.stockLeft, 5)
    }

    func testFleetCarWithoutStockCostsFiftyPercentMore() throws {
        let none = try buyTaxiCar(stockQuantity: 0)
        XCTAssertGreaterThan(none.price, 0)
        XCTAssertEqual(none.cash, none.price * 1.5, accuracy: 2)
    }

    func testContractUnitsReplaceBusinessDemandOfTheSeller() throws {
        var (e, id) = try start("law")
        let sellerID = "co:\(id)"
        e.update { s, _, _ in
            let co = s.company(id)!
            XCTAssertEqual(ExternalSupply.contractedUnits(s, co), 0)
            XCTAssertEqual(ExternalSupply.replacedDemand(s, co, demand: 100), 0)
            _ = SupplierBook.put(&s, SupplierContract(id: 9001, companyID: 999, good: self.good("legal"), source: .seller(sellerID), sellerName: "x", unitPrice: 10, unitsPerWeek: 30, startWeek: 0, endWeek: 99))
            _ = SupplierBook.put(&s, SupplierContract(id: 9002, companyID: 998, good: self.good("legal"), source: .seller(sellerID), sellerName: "y", unitPrice: 10, unitsPerWeek: 40, startWeek: 0, endWeek: 99))
            XCTAssertEqual(ExternalSupply.contractedUnits(s, co), 70)
            XCTAssertEqual(ExternalSupply.replacedDemand(s, co, demand: 100), 50)
            XCTAssertEqual(ExternalSupply.replacedDemand(s, co, demand: 400), 70)
        }
    }

    func testALowCashShopStillRestocksSomeAndSells() throws {
        var (e, id) = try start("cafe")
        var week = 0.0
        var budgets: [Double] = []
        var stock = 0.0
        e.update { s, d, _ in
            let co = s.company(id)!
            week = ManagerModel.weekCost(s, co, data: d)
            for cash in [0.0, week * 0.5, week, week * 1.2, week * 2, week * 4] {
                s.cash = cash
                budgets.append(GoodsFlow.restockBudget(s, s.company(id)!, data: d))
            }
            s.cash = week * 0.8
            let inventoryBefore = s.company(id)!.inventory
            _ = s.takeMarketGoods(owner: s.playerOwner, good: self.good("flour"), quantity: 1_000_000, countryCode: co.countryCode, forBusiness: id)
            GoodsRestock.run(&s, companyIndex: s.companyIndex(id)!, data: d)
            stock = s.company(id)!.inventory - inventoryBefore
        }
        XCTAssertGreaterThan(stock, 0)
        XCTAssertEqual(budgets[0], 0)
        for k in 1..<budgets.count { XCTAssertGreaterThanOrEqual(budgets[k], budgets[k - 1]) }
        XCTAssertGreaterThan(budgets[1], 0)
        XCTAssertLessThan(budgets[2] - budgets[1], week * 0.5)
        XCTAssertGreaterThan(budgets[3] - budgets[2], -1)
    }
}
