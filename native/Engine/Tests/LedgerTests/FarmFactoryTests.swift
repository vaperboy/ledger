import XCTest
import GameCore
import Countries
import Finance
import Production
import Property
@testable import Businesses
@testable import SaveSystem
@testable import Simulation

final class FarmFactoryTests: XCTestCase {
    func company(_ trade: String, weeks: Int = 0) throws -> (GameEngine, Int) {
        var e = try ScenarioTests.engine("UK", seed: 11)
        let id = ScenarioTests.start(&e, trade)
        for _ in 0..<(weeks * 7) { _ = e.nextDay() }
        return (e, id)
    }

    func testANewFarmOpensWithAWorkingLineAndAutoSell() throws {
        let (e, id) = try company("farm", weeks: 6)
        let co = try XCTUnwrap(e.state.company(id))
        XCTAssertEqual(co.status, .open)
        let lines = FarmFactory.lines(e.state, companyID: id)
        XCTAssertEqual(lines.map(\.recipeID), ["extract-grain"])
        XCTAssertGreaterThan(lines[0].lastBatches, 0)
        XCTAssertTrue(GoodsMarket.autoSellGoods(e.state).contains(GoodID(rawValue: "grain")))
        XCTAssertGreaterThan(co.lastWeek.revenue, 0)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "\(Ledger.gaps(e.state))")
    }

    func testAFarmWithoutALineEarnsNothing() throws {
        var (e, id) = try company("farm", weeks: 2)
        e.update { s, _, _ in s.productionLines = [] }
        for _ in 0..<(4 * 7) { _ = e.nextDay() }
        let co = try XCTUnwrap(e.state.company(id))
        XCTAssertEqual(co.lastWeek.revenue, 0)
        XCTAssertEqual(co.lastWeek.units, 0)
    }

    func testAnOldFarmIsConvertedWithMachinesAtNoValue() throws {
        var (e, id) = try company("farm", weeks: 2)
        e.update { s, _, _ in
            for line in s.productionLines { for m in s.machineRecords(inLine: line.id) { try? s.holdings.remove(m.ref) } }
            s.productionLines = []
        }
        let cash = e.state.cash
        let worth = e.netWorth.total
        e.update { s, _, _ in FarmFactory.convert(&s) }
        let lines = FarmFactory.lines(e.state, companyID: id)
        XCTAssertEqual(lines.count, 1)
        XCTAssertGreaterThan(e.state.machineCount(inLine: lines[0].id), 0)
        XCTAssertEqual(e.state.cash, cash)
        XCTAssertEqual(e.netWorth.total, worth, accuracy: 1)
        e.update { s, _, _ in FarmFactory.convert(&s) }
        XCTAssertEqual(FarmFactory.lines(e.state, companyID: id).count, 1)
    }

    func testTheSaveStepGivesAnOldFarmItsLineAndKeepsTheMoney() throws {
        var (e, id) = try company("farm", weeks: 2)
        e.update { s, _, _ in
            for line in s.productionLines { for m in s.machineRecords(inLine: line.id) { try? s.holdings.remove(m.ref) } }
            s.productionLines = []
        }
        let raw = try XCTUnwrap(JSONDecoder().decode(JSONValue.self, from: JSONEncoder().encode(e.state)).object)
        let after = try JSONDecoder().decode(GameState.self, from: JSONEncoder().encode(JSONValue.object(FarmLineMigration.apply(raw))))
        XCTAssertEqual(FarmFactory.lines(after, companyID: id).count, 1)
        XCTAssertEqual(after.cash, e.state.cash)
        XCTAssertEqual(Ledger.gaps(after).count, Ledger.gaps(e.state).count)
    }

    func testAFarmStillBeingSetUpBuysItsLineFromTheChecklist() throws {
        var e = try ScenarioTests.engine("UK", seed: 11)
        var id = 0
        e.update { s, data, ctx in
            guard case .success(let i) = CompanySetup.create(&s, tradeID: "farm", cityID: s.player.cityID, data: data, context: ctx) else { return }
            id = i
            Payments.injectCash(&s, companyID: id, amount: 20_000_000)
        }
        XCTAssertNotNil(e.openingChecklist(companyID: id).first { $0.id == "line" && !$0.isDone })
        XCTAssertNotNil(e.setUpProductionLines(companyID: id).failure)
        e.update { s, data, _ in
            let bd = data.catalog["farm"]!
            let listings = CompanySetup.listings(for: s.company(id)!, bd, World(state: s, data: data))
            _ = CompanySetup.setPremises(&s, companyID: id, listing: listings[0], data: data)
        }
        let cash = e.state.cash
        let worth = e.netWorth.total
        XCTAssertNil(e.setUpProductionLines(companyID: id).failure)
        XCTAssertLessThan(e.state.cash, cash)
        XCTAssertEqual(e.netWorth.total, worth, accuracy: 1)
        XCTAssertNotNil(e.openingChecklist(companyID: id).first { $0.id == "line" && $0.isDone })
    }

    func testEveryFarmAndFactoryChoiceHasARecipe() throws {
        let catalogue = try XCTUnwrap(GoodsUse.catalogue)
        let e = try ScenarioTests.engine("UK", seed: 11)
        for (trade, knob) in [("farm", "mix"), ("factory", "line")] {
            let bd = try XCTUnwrap(e.data.catalog[trade])
            let options = try XCTUnwrap(bd.knobs.first { $0.id == knob }?.options)
            let recipes = trade == "farm" ? FarmFactory.farmRecipes.map { [$0] } : FarmFactory.factoryRecipes
            XCTAssertEqual(options.count, recipes.count, trade)
            for id in recipes.flatMap({ $0 }) { XCTAssertNotNil(catalogue.recipe(id), id) }
        }
    }
}

extension FarmFactoryTests {
    private func dropWorkers(_ e: inout GameEngine, _ id: Int) {
        e.update { s, data, _ in
            if let i = s.companyIndex(id) { s.companies[i].ownerHours = 0 }
            for member in s.staff(ofBusiness: id) where member.role == "farmh" { _ = Dismissal.dismiss(&s, companyID: id, staffID: member.id, reason: .redundancy, data: data) }
        }
    }

    func testAStoppedLineWarnsTheOwnerWithoutAManager() throws {
        var (e, id) = try company("farm", weeks: 3)
        XCTAssertNil(e.lineStaffShortage(companyID: id))
        dropWorkers(&e, id)
        for _ in 0..<14 { _ = e.nextDay() }
        let short = try XCTUnwrap(e.lineStaffShortage(companyID: id))
        XCTAssertEqual(short.role, "farmh")
        XCTAssertEqual(short.stopped, 1)
        XCTAssertGreaterThan(short.missing, 0)
        XCTAssertEqual(FarmFactory.lines(e.state, companyID: id)[0].lastBatches, 0)
        XCTAssertEqual(e.state.messages.filter { $0.title.contains("not enough workers") }.count, 1)
    }

    private func farmWithManager(_ authority: Authority) throws -> (GameEngine, Int) {
        var (e, id) = try company("farm", weeks: 3)
        e.update { s, _, _ in Payments.injectCash(&s, companyID: id, amount: 20_000_000) }
        let candidates = try XCTUnwrap(e.searchManagers(companyID: id))
        XCTAssertEqual(e.hireManager(personID: candidates[0].id, companyID: id, monthlyWage: candidates[0].askingMonthlyWage * 1.3), .ok)
        _ = e.setManagerAuthority(companyID: id, authority: authority)
        dropWorkers(&e, id)
        return (e, id)
    }

    func testAManagerHiresForAStoppedLine() throws {
        var (e, id) = try farmWithManager(.fullTrust)
        for _ in 0..<(12 * 7) {
            for m in e.openDecisions where m.actionID.hasPrefix("pay29") { e.answer(messageID: m.id, option: 0) }
            _ = e.nextDay()
        }
        XCTAssertNil(e.lineStaffShortage(companyID: id))
        XCTAssertGreaterThan(FarmFactory.lines(e.state, companyID: id)[0].lastBatches, 0)
    }

    func testAManagerWhoAsksFirstPutsTheHireToTheOwner() throws {
        var (e, id) = try farmWithManager(.asksFirst)
        var asked = false
        for _ in 0..<(12 * 7) where !asked {
            _ = e.nextDay()
            asked = e.openDecisions.contains { $0.companyID == id && $0.actionID == "prop" && $0.value("data")["t"].string == "fill" }
        }
        XCTAssertTrue(asked)
        XCTAssertNotNil(e.lineStaffShortage(companyID: id))
    }

    func testTheGoodsReadAndTheLowestPrice() throws {
        var (e, id) = try company("farm", weeks: 6)
        let grain = GoodID(rawValue: "grain")
        let item = try XCTUnwrap(e.companyGoodSales(companyID: id).first)
        XCTAssertEqual(item.row.good, grain)
        XCTAssertTrue(item.autoSells)
        XCTAssertGreaterThan(item.average, 0)
        XCTAssertGreaterThan(item.soldUnits, 0)
        e.setAutoSellFloor(grain, price: item.row.price * 10)
        for _ in 0..<14 { _ = e.nextDay() }
        let held = try XCTUnwrap(e.companyGoodSales(companyID: id).first)
        XCTAssertEqual(held.soldUnits, 0)
        XCTAssertGreaterThan(held.stock, 0)
        e.setAutoSellFloor(grain, price: 0)
        for _ in 0..<7 { _ = e.nextDay() }
        XCTAssertGreaterThan(try XCTUnwrap(e.companyGoodSales(companyID: id).first).soldUnits, 0)
    }
}

extension FarmFactoryTests {
    private func madeWithOneWorker(_ trade: String, role: String) throws -> Double {
        var (e, id) = try company(trade, weeks: 3)
        e.update { s, data, _ in
            Payments.injectCash(&s, companyID: id, amount: 20_000_000)
            if let i = s.companyIndex(id) { s.companies[i].ownerHours = 0 }
            for member in s.staff(ofBusiness: id).filter({ FarmFactory.productionRoles.contains($0.role) }).sorted(by: { ($0.role == role ? 0 : 1, $0.id) < ($1.role == role ? 0 : 1, $1.id) }).dropFirst() {
                _ = Dismissal.dismiss(&s, companyID: id, staffID: member.id, reason: .redundancy, data: data)
            }
        }
        var batches = 0
        for _ in 0..<12 {
            for _ in 0..<7 { _ = e.nextDay() }
            batches += FarmFactory.lines(e.state, companyID: id)[0].lastBatches
        }
        return Double(batches)
    }

    func testAFarmWithOneFarmHandStillGrows() throws {
        XCTAssertGreaterThan(try madeWithOneWorker("farm", role: "farmh"), 0)
    }

    func testAFactoryShortOfACrewStillMakesGoods() throws {
        XCTAssertGreaterThan(try madeWithOneWorker("factory", role: "operator"), 0)
    }
}
