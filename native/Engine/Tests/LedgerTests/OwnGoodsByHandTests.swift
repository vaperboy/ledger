import XCTest
import GameCore
import Finance
import Businesses
import Production
@testable import Simulation

final class OwnGoodsByHandTests: XCTestCase {
    private let flour = GoodID(rawValue: "flour")

    private func world() throws -> (e: GameEngine, factory: Int, cafe: Int) {
        var e = try ScenarioTests.engine("UK", seed: 11)
        _ = ScenarioTests.start(&e, "farm")
        let factory = ScenarioTests.start(&e, "factory")
        let cafe = ScenarioTests.start(&e, "cafe")
        _ = e.openCompany(companyID: cafe)
        e.update { s, _, _ in
            for i in s.companies.indices { s.companies[i].status = .open }
            for r in s.holdings.held(by: s.playerOwner, kind: .stockLot) { _ = try? s.holdings.remove(r.ref) }
        }
        let gap = try XCTUnwrap(e.chainGap(companyID: cafe, good: flour))
        let site = try XCTUnwrap(gap.sites.first { $0.companyID == factory })
        guard case .ok = e.closeChainGap(recipeID: gap.recipeID, site: site) else {
            XCTFail("the flour line should be added")
            return (e, factory, cafe)
        }
        e.update { s, _, _ in
            let code = GroupChain.country(s, s.company(factory)!)
            s.addHolding(.stockLot, owner: s.playerOwner, detail: [
                MarketStockDetail.good: .string("flour"), MarketStockDetail.quantity: .number(100_000), MarketStockDetail.unitCost: .number(1),
                MarketStockDetail.value: .number(100_000), MarketStockDetail.week: .number(Double(s.week)), MarketStockDetail.warehouse: .number(0),
                MarketStockDetail.country: .string(code), MarketStockDetail.maker: .number(Double(factory)),
            ])
        }
        return (e, factory, cafe)
    }

    private func held(_ e: GameEngine, _ cafe: Int) throws -> Double {
        let co = try XCTUnwrap(e.state.company(cafe))
        return e.state.suppliedStockQuantity(good: flour, countryCode: GroupChain.country(e.state, co), forBusiness: cafe)
    }

    func testWithoutAManagerOwnGoodsDoNotComeByThemselves() throws {
        var (e, _, cafe) = try world()
        e.runBuildWeeks(1)
        XCTAssertEqual(try held(e, cafe), 0)
    }

    func testWithAManagerOwnGoodsStillComeByThemselves() throws {
        var (e, _, cafe) = try world()
        e.update { s, _, _ in s.appointManager(personID: 999_999, ofBusiness: cafe, monthlyWage: 0) }
        e.runBuildWeeks(1)
        XCTAssertGreaterThan(try held(e, cafe), 0)
    }

    func testAnOldSaveOrdersItsOwnGoodsByHandAndIsWarned() throws {
        var (e, _, cafe) = try world()
        e.supplierPickCheapest(companyID: cafe)
        e.update { s, data, _ in
            s.rest[SupplyOrders.ownGoodsKey] = nil
            SupplyOrders.orderOwnGoodsByHand(&s, data: data)
        }
        XCTAssertEqual(SupplierBook.contracts(e.state, companyID: cafe, good: flour).map(\.isOwn), [true])
        let line = try XCTUnwrap(e.supplyOutlook(companyID: cafe)?.lines.first { $0.good == flour })
        XCTAssertTrue(line.isShort)
        XCTAssertTrue(e.supplyAlerts().contains { $0.companyID == cafe })
        let result = e.orderSupply(companyID: cafe, good: flour)
        XCTAssertGreaterThan(result.units, 0)
        XCTAssertGreaterThan(try XCTUnwrap(e.supplyOutlook(companyID: cafe)?.lines.first { $0.good == flour }).onTheWay, 0)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "\(Ledger.gaps(e.state))")
    }

    func testARunningPlayerDealIsKept() throws {
        var (e, _, cafe) = try world()
        e.mirrorSupplyDeals([SupplyDealTerm(dealID: "d1", companyID: cafe, good: flour, quantity: 10, unitPrice: 0.5, currency: "GBP", sellerName: "Ola Nordmann")])
        e.update { s, data, _ in
            s.rest[SupplyOrders.ownGoodsKey] = nil
            SupplyOrders.orderOwnGoodsByHand(&s, data: data)
        }
        XCTAssertEqual(SupplierBook.contracts(e.state, companyID: cafe, good: flour).map(\.sellerName), ["Ola Nordmann"])
    }

    private func registerSecondCafe(_ e: inout GameEngine) throws -> Int {
        e.update { s, _, _ in s.cash += 2_000_000 }
        guard case .success(let id) = e.register(tradeID: "cafe", cityID: e.state.player.cityID, name: "Second") else {
            XCTFail("the second cafe should be registered")
            throw CocoaError(.featureUnsupported)
        }
        let choice = try XCTUnwrap(e.salesItemChoices(companyID: id).first { $0.reason == nil })
        _ = e.setItemOffered(companyID: id, itemID: choice.id, on: true)
        return id
    }

    func testTheFirstOrderOfANewCompanyComesFromOwnProductionAndOnlyWhenOrdered() throws {
        var (e, _, _) = try world()
        let second = try registerSecondCafe(&e)
        e.runBuildWeeks(1)
        XCTAssertEqual(try held(e, second), 0)
        XCTAssertTrue(e.orderOpeningStock(companyID: second))
        XCTAssertEqual(SupplierBook.contracts(e.state, companyID: second, good: flour).map(\.isOwn), [true])
        XCTAssertGreaterThan(try held(e, second), 0)
    }

    func testAnEmptyOwnStoreStillGivesANewCompanyItsFirstGoods() throws {
        var (e, _, _) = try world()
        e.update { s, _, _ in for r in s.holdings.held(by: s.playerOwner, kind: .stockLot) { _ = try? s.holdings.remove(r.ref) } }
        let second = try registerSecondCafe(&e)
        XCTAssertTrue(e.orderOpeningStock(companyID: second))
        XCTAssertGreaterThan(e.state.company(second)?.inventory ?? 0, 0)
    }
}
