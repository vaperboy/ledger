import XCTest
import GameCore
import Finance
import PlayerMarket
import Production
import Property
@testable import Businesses
@testable import Simulation

final class GroupChainTests: XCTestCase {
    let grain = GoodID(rawValue: "grain")
    let flour = GoodID(rawValue: "flour")

    func world() throws -> (e: GameEngine, farm: Int, factory: Int, cafe: Int) {
        var e = try ScenarioTests.engine("UK", seed: 11)
        let farm = ScenarioTests.start(&e, "farm")
        let factory = ScenarioTests.start(&e, "factory")
        let cafe = ScenarioTests.start(&e, "cafe")
        _ = e.openCompany(companyID: cafe)
        e.update { s, _, _ in
            for i in s.companies.indices { s.companies[i].status = .open }
            for r in s.holdings.held(by: s.playerOwner, kind: .stockLot) { _ = try? s.holdings.remove(r.ref) }
        }
        return (e, farm, factory, cafe)
    }

    func give(_ e: inout GameEngine, good: GoodID, units: Double, maker: Int, unitCost: Double = 100) {
        e.update { s, _, _ in
            let code = GroupChain.country(s, s.company(maker)!)
            s.addHolding(.stockLot, owner: s.playerOwner, detail: [
                MarketStockDetail.good: .string(good.rawValue), MarketStockDetail.quantity: .number(units), MarketStockDetail.unitCost: .number(unitCost),
                MarketStockDetail.value: .number(units * unitCost), MarketStockDetail.week: .number(Double(s.week)), MarketStockDetail.warehouse: .number(0),
                MarketStockDetail.country: .string(code), MarketStockDetail.maker: .number(Double(maker)),
            ])
        }
    }

    @discardableResult
    func pull(_ e: inout GameEngine, buyer: Int, good: GoodID, units: Double) -> Double {
        var moved = 0.0
        e.update { s, _, _ in moved = GroupChain.pull(&s, buyer: s.company(buyer)!, good: good, quantity: units, into: 0, asInventory: true) }
        return moved
    }

    func freightPaid(_ e: GameEngine, _ company: Int) -> Double {
        -AccountingLedger.rows(e.state, businessID: company).filter { $0.label == GroupChain.freightLabel }.reduce(0) { $0 + $1.amount }
    }

    func testFarmGoodsGoToTheCafeWithFreightAndTheBooksBalance() throws {
        var (e, farm, _, cafe) = try world()
        give(&e, good: grain, units: 500, maker: farm)
        let inventory = e.state.company(cafe)!.inventory
        XCTAssertEqual(pull(&e, buyer: cafe, good: grain, units: 200), 200, accuracy: 0.001)
        let code = GroupChain.country(e.state, e.state.company(cafe)!)
        XCTAssertEqual(e.state.suppliedStockQuantity(good: grain, countryCode: code, forBusiness: cafe), 200, accuracy: 0.001)
        XCTAssertEqual(e.state.stockHeld(of: grain), 300, accuracy: 0.001)
        XCTAssertEqual(e.state.company(cafe)!.inventory - inventory, 20_000, accuracy: 1)
        XCTAssertGreaterThan(freightPaid(e, cafe), 0)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "\(Ledger.gaps(e.state))")
    }

    func testALinkSwitchedOffMovesNothing() throws {
        var (e, farm, _, cafe) = try world()
        give(&e, good: grain, units: 500, maker: farm)
        e.setChainLink(companyID: cafe, good: grain, on: false)
        XCTAssertEqual(pull(&e, buyer: cafe, good: grain, units: 200), 0)
        XCTAssertEqual(freightPaid(e, cafe), 0)
        XCTAssertEqual(e.groupChain().node(cafe)?.needs.first { $0.good == grain }?.state, .off)
        e.setChainLink(companyID: cafe, good: grain, on: true)
        XCTAssertGreaterThan(pull(&e, buyer: cafe, good: grain, units: 200), 0)
    }

    func testFreightCostsMoreToAnotherTown() {
        let near = GroupChain.freight(good: grain, quantity: 1000, unitCost: 100, distance: "town")
        let far = GroupChain.freight(good: grain, quantity: 1000, unitCost: 100, distance: "home")
        XCTAssertGreaterThan(near, 0)
        XCTAssertGreaterThan(far, near)
    }

    func testAGapShowsOutsideMoneyAndClosingItAddsALine() throws {
        var (e, _, factory, cafe) = try world()
        let chain = e.groupChain()
        let need = try XCTUnwrap(chain.node(cafe)?.needs.first { $0.good == flour })
        XCTAssertEqual(need.state, .gap)
        XCTAssertGreaterThan(need.monthlyOutside, 0)
        XCTAssertEqual(chain.monthlyOutside, chain.nodes.reduce(0) { $0 + $1.monthlyOutside }, accuracy: 0.5)
        let gap = try XCTUnwrap(e.chainGap(companyID: cafe, good: flour))
        XCTAssertEqual(gap.recipeID, "mill-flour")
        XCTAssertGreaterThan(gap.cost, 0)
        let site = try XCTUnwrap(gap.sites.first { $0.companyID == factory })
        guard case .ok(let line) = e.closeChainGap(recipeID: gap.recipeID, site: site) else { return XCTFail("the line should be added") }
        XCTAssertGreaterThan(e.state.machineCount(inLine: line), 0)
        XCTAssertEqual(e.groupChain().node(cafe)?.needs.first { $0.good == flour }?.state, .flows)
    }

    func testSigningTheDealOfferedOnAGapGivesTheTermsOnThePaper() throws {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 61, computerPlayers: .full)
        let cafe = ScenarioTests.start(&e, "cafe")
        _ = e.openCompany(companyID: cafe)
        e.update { s, _, _ in for i in s.companies.indices { s.companies[i].status = .open } }
        let needs = e.groupChain().node(cafe)?.needs.filter { $0.state == .gap } ?? []
        let good = try XCTUnwrap(needs.first { $0.good == flour }?.good)
        XCTAssertNil(e.chainGap(companyID: cafe, good: good)?.deal)
        e.update { s, data, _ in
            let code = GroupChain.country(s, s.company(cafe)!)
            s.addHolding(.stockLot, owner: .player("seller-1"), detail: [
                MarketStockDetail.good: .string(good.rawValue), MarketStockDetail.quantity: .number(100_000), MarketStockDetail.unitCost: .number(1),
                MarketStockDetail.value: .number(100_000), MarketStockDetail.week: .number(Double(s.week)), MarketStockDetail.warehouse: .number(0),
                MarketStockDetail.country: .string(code),
            ])
            var market = s.marketWorld
            _ = s.supplierOpenListing(sellerID: "seller-1", good: good, countryCode: code, quantity: 100_000, price: 1, world: &market, catalog: MarketCatalog(state: s, data: data))
            s.marketWorld = market
        }
        let pick = (good, try XCTUnwrap(e.chainGap(companyID: cafe, good: good)?.deal))
        guard case .signed(let row) = e.supplierChoose(companyID: cafe, good: pick.0, sellerID: pick.1.sellerID) else { return XCTFail("the deal on the paper should sign") }
        XCTAssertEqual(row.unitsPerWeek, pick.1.weeklyUnits)
        XCTAssertEqual(row.sellerName, pick.1.sellerName)
        XCTAssertNotEqual(e.chainGap(companyID: cafe, good: pick.0)?.deal?.sellerID, pick.1.sellerID)
    }

    func testTheFactoryDrawsItsFarmsGrainBeforeImporting() throws {
        var (e, farm, factory, cafe) = try world()
        let gap = try XCTUnwrap(e.chainGap(companyID: cafe, good: flour))
        let site = try XCTUnwrap(gap.sites.first { $0.companyID == factory })
        guard case .ok(let line) = e.closeChainGap(recipeID: gap.recipeID, site: site) else { return XCTFail("the line should be added") }
        e.update { s, data, _ in
            for _ in 0..<(s.productionLine(line).flatMap { GoodsUse.catalogue?.recipe($0.recipeID)?.workers } ?? 0) {
                let p = Hiring.generateCandidate(role: "operator", company: s.company(factory), tier: "mid", state: &s, data: data)
                s.people[p.id] = p
                _ = Hiring.hire(p.id, into: factory, monthlyWage: p.askingMonthlyWage, state: &s, data: data)
            }
        }
        give(&e, good: grain, units: 100_000, maker: farm)
        e.runBuildWeeks(1)
        XCTAssertGreaterThan(freightPaid(e, factory), 0, "grain came from the farm")
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "\(Ledger.gaps(e.state))")
    }

    func testAnOldSaveWithoutChainSettingsHasEveryLinkOn() throws {
        var (e, _, _, cafe) = try world()
        e.update { s, _, _ in s.rest["chn"] = nil }
        let loaded = try JSONDecoder().decode(GameState.self, from: JSONEncoder().encode(e.state))
        XCTAssertTrue(GroupChain.isOn(loaded, companyID: cafe, good: grain))
    }
}
