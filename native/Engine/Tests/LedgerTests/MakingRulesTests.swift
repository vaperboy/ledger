import XCTest
import GameCore
import Countries
import Finance
import Production
@testable import Businesses
@testable import Simulation

final class MakingRulesTests: XCTestCase {
    private func company(_ trade: String, weeks: Int) throws -> (GameEngine, Int) {
        var e = try ScenarioTests.engine("UK", seed: 11)
        let id = ScenarioTests.start(&e, trade)
        for _ in 0..<(weeks * 7) { _ = e.nextDay() }
        return (e, id)
    }

    func testFieldsHaveSteadyNamesAndAHarvestDay() throws {
        let (e, id) = try company("farm", weeks: 1)
        let line = try XCTUnwrap(FarmFactory.lines(e.state, companyID: id).first)
        let field = try XCTUnwrap(e.field(line: line.id))
        XCTAssertFalse(field.name.isEmpty)
        XCTAssertEqual(field.name, e.field(line: line.id)?.name)
        XCTAssertEqual(field.harvestInDays, 7 - e.state.day)
        XCTAssertNotEqual(FieldRules.name(seed: 1, position: 0), FieldRules.name(seed: 1, position: 1))
    }

    func testADormantCropIsHarvestedWhenItsSeasonReturns() {
        let days = FieldRules.harvestDays(week: 39, day: 0) { $0 == .winter ? 0 : 1 }
        XCTAssertEqual(days, 13 * 7 + 7)
    }

    func testARestedFieldGivesMoreAndAnOverworkedFieldGivesLess() {
        var soil = FieldRules.Soil()
        for _ in 0..<FieldRules.overworkAfterWeeks { soil = FieldRules.worked(soil) }
        XCTAssertEqual(soil.quality, 1)
        for _ in 0..<200 { soil = FieldRules.worked(soil) }
        XCTAssertEqual(soil.quality, FieldRules.worstSoil, accuracy: 1e-9)
        soil.restedWeeks = 0
        for _ in 0..<FieldRules.restWeeks { soil = FieldRules.worked(soil) }
        XCTAssertFalse(soil.resting)
        XCTAssertEqual(soil.quality, FieldRules.restedSoil)
        XCTAssertEqual(soil.workedWeeks, 0)
    }

    func testARestingFieldMakesNothing() throws {
        var (e, id) = try company("farm", weeks: 3)
        let line = try XCTUnwrap(FarmFactory.lines(e.state, companyID: id).first)
        XCTAssertGreaterThan(line.lastBatches, 0)
        e.setFieldResting(line: line.id, resting: true)
        for _ in 0..<7 { _ = e.nextDay() }
        XCTAssertEqual(e.state.productionLine(line.id)?.lastBatches, 0)
        XCTAssertNotNil(e.field(line: line.id)?.restingWeeksLeft)
    }

    func testWeatherMovesFieldsOnlyALittle() {
        for kind in ["sun", "mixed", "rain", "heat", "cold", "snow", "storm"] {
            XCTAssertGreaterThanOrEqual(FieldRules.weatherFactor(kind: kind), 0.85)
            XCTAssertLessThanOrEqual(FieldRules.weatherFactor(kind: kind), 1.05)
        }
    }

    func testTheNightShiftCostsMorePerHour() {
        XCTAssertEqual(NightShift.pay(weeklyWages: 1000, batches: 10, dayBatches: 10), 0)
        XCTAssertEqual(NightShift.pay(weeklyWages: 1000, batches: 15, dayBatches: 10), 1000 * NightShift.premium / 3, accuracy: 0.001)
    }

    func testANightShiftLetsTheMachinesRunLonger() throws {
        let catalogue = try ProductionCatalogue.bundled()
        let recipe = try XCTUnwrap(catalogue.recipe("extract-grain"))
        let line = ProductionLine(id: 1, building: AssetRef(kind: .building, id: 1), machines: [ProductionMachine(id: 1, kind: recipe.machine)],
                                  workers: (1...8).map { ProductionWorker(id: $0, hourlyWage: 1) }, recipeID: recipe.id)
        let warehouse = Warehouse(owner: .player("p"), building: line.building, capacity: 1_000_000_000)
        let day = ProductionCapacity.assess(line: line, recipe: recipe, warehouse: warehouse, catalogue: catalogue, season: .summer)
        let night = ProductionCapacity.assess(line: line, recipe: recipe, warehouse: warehouse, catalogue: catalogue, season: .summer, machineHoursFactor: NightShift.machineHoursFactor)
        XCTAssertGreaterThan(night.byMachines, day.byMachines)
    }

    func testSellingAheadPaysOnTheDayAndCannotBeDoubled() throws {
        var (e, id) = try company("farm", weeks: 4)
        let line = try XCTUnwrap(FarmFactory.lines(e.state, companyID: id).first)
        let offer = try XCTUnwrap(e.forwardOffer(line: line.id))
        XCTAssertFalse(offer.buyer.isEmpty)
        XCTAssertTrue(e.agreeForwardSale(line: line.id))
        XCTAssertNil(e.forwardOffer(line: line.id))
        XCTAssertEqual(e.forwardOrders(companyID: id).count, 1)
        for _ in 0..<((ForwardSales.weeksAhead + 1) * 7) { _ = e.nextDay() }
        XCTAssertTrue(e.forwardOrders(companyID: id).isEmpty)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "\(Ledger.gaps(e.state))")
    }

    func testTestingBeforeLaunchRaisesTheProduct() throws {
        var (e, id) = try company("webdev", weeks: 1)
        e.update { s, d, _ in
            if let i = s.companyIndex(id) { s.companies[i].status = .open }
            _ = SoftwareProducts.start(&s, companyID: id, type: "shop", model: "sub", coders: 2, data: d)
            guard let i = s.companyIndex(id) else { return }
            var sw = s.companies[i].value(CompanyKey.softwareProducts)
            sw["phase"] = "beta"; sw["prog"] = 0.6
            s.companies[i].set(CompanyKey.softwareProducts, sw)
        }
        let outlook = try XCTUnwrap(e.softwareOutlook(companyID: id))
        XCTAssertEqual(outlook.testOwn + outlook.testOthers, SoftwareProducts.testers)
        XCTAssertTrue(e.startSoftwareTrial(companyID: id))
        XCTAssertFalse(e.startSoftwareTrial(companyID: id))
        XCTAssertGreaterThan(try XCTUnwrap(e.softwareProduct(companyID: id)).spent, 0)
        for _ in 0..<((SoftwareProducts.trialWeeks + 1) * 7) { _ = e.nextDay() }
        let after = try XCTUnwrap(e.softwareProduct(companyID: id))
        XCTAssertNil(after.trialWeeksLeft)
        XCTAssertEqual(after.trialBoost, SoftwareProducts.trialBoost(own: 0), accuracy: 1e-9)
    }

    func testASoftwareSubscriptionPriceIsAMonthAndAYearOfWeeksCollectsTwelveOfThem() {
        var sw: JSONValue = .object(["phase": "live", "prog": 1, "model": "sub", "price": 1200, "devs": 1, "selfH": 0, "cust": 40])
        var trust = 0.0
        var random = DeterministicRandom(seed: 7)
        let week = SoftwareProducts.step(&sw, name: "Till", quality: 0.5, trust: &trust, burn: 1000, random: &random, scale: { $0 })
        XCTAssertGreaterThan(sw["cust"].double, 0)
        XCTAssertEqual(week.revenue * 52, sw["cust"].double * 1200 * 12, accuracy: 0.01)
    }

    func testAShortForwardSaleIsPaidForWhatWasSentAndFinedForTheRest() throws {
        var (e, id) = try company("farm", weeks: 1)
        let grain = GoodID(rawValue: "grain")
        let subsidy = try XCTUnwrap(e.data.catalog["farm"]).trait("subsidy") ?? 0
        e.update { s, d, _ in
            let home = s.homeCountryCode
            _ = s.takeMarketGoods(owner: s.playerOwner, good: grain, quantity: 1_000_000_000, countryCode: home)
            s.addMarketStock(owner: s.playerOwner, good: grain, quantity: 60, unitCost: 4, countryCode: home)
            guard let i = s.companyIndex(id) else { return }
            var store = VolumeContracts.store(s.companies[i])
            store["fwd"] = .array([.object(["id": 1, "who": "Mill", "g": .string("grain"), "u": 100, "p": 10, "w": .number(Double(s.week)), "cc": .string(home)])])
            s.companies[i].set(CompanyKey.salesWays, store)
            s.companies[i].activity.week = [:]
            let cash = s.cash
            s.settleForwardSales(data: d)
            XCTAssertEqual(s.cash - cash, 600 + jsRound(600 * subsidy) - 40, accuracy: 0.01)
            XCTAssertEqual(s.companies[i].activity.week["rev"] ?? 0, 600 + jsRound(600 * subsidy), accuracy: 0.01)
            XCTAssertEqual(s.companies[i].activity.week["fine"] ?? 0, 40, accuracy: 0.01)
            XCTAssertEqual(s.marketStock(of: s.playerOwner, good: grain, countryCode: home), 0)
            XCTAssertTrue(ForwardSales.orders(s.companies[i]).isEmpty)
        }
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "\(Ledger.gaps(e.state))")
    }
}
