import XCTest
import GameCore
import Finance
import Businesses
import Property
import Simulation

final class TogetherPhoneTests: XCTestCase {
    private func shopBuilding() throws -> (GameEngine, String, AssetRef) {
        var e = try BuildTestSupport.engine()
        let city = BuildTestSupport.cityID(e)
        let map = try XCTUnwrap(e.cityMap(cityID: city))
        let shop = try XCTUnwrap(map.free().first { $0.place.kind == .shopBuilding && $0.place.floorM2 > 0 })
        let ref = try XCTUnwrap(e.adoptCityDeed(CityDeed(placeID: shop.id, countryCode: map.countryCode, cityID: city, tenure: .own, price: shop.price)))
        return (e, shop.id, ref)
    }

    func testAnEmptyBuildingBecomesFlatsOnlyWhenTheWorkIsDone() throws {
        var (e, place, ref) = try shopBuilding()
        let cash = e.state.cash
        XCTAssertNil(e.cityUseBlock(placeID: place))
        XCTAssertNil(e.cityUseHold(placeID: place))
        XCTAssertEqual(e.cityUseHold(placeID: "nowhere"), .notOwned)
        XCTAssertTrue(e.beginCityUseChange(placeID: place, kind: .apartments, cost: 50_000, readyAt: 1000))
        XCTAssertNotNil(e.cityUseBlock(placeID: place))
        XCTAssertEqual(e.cityUseHold(placeID: place), .underWay)
        e.finishCityUseChanges(now: 999)
        XCTAssertNil(e.state.building(ref))
        e.finishCityUseChanges(now: 1000)
        XCTAssertEqual(e.state.building(ref)?.kind, .apartments)
        XCTAssertNil(e.cityUseWork(placeID: place))
        XCTAssertEqual(e.state.cityRecord(placeID: place)?.ref, ref)
        XCTAssertEqual(e.state.cash, cash)
        e.finishCityUseChanges(now: 2000)
        XCTAssertEqual(e.state.building(ref)?.kind, .apartments)
    }

    func testSoldMachinesLeaveTheSellerAndArriveAtTheBuyerOnce() throws {
        var (seller, id) = try machineShop()
        XCTAssertTrue(seller.hasKeepableMachines(companyID: id))
        let plain = try XCTUnwrap(seller.windUpTerms(companyID: id))
        let keeping = try XCTUnwrap(seller.windUpTerms(companyID: id, keepingMachines: true))
        XCTAssertLessThan(keeping.saleValue, plain.saleValue)
        XCTAssertTrue(seller.windUpCompany(companyID: id, keepingMachines: true))
        let machine = try XCTUnwrap(seller.closingSaleMachines().first)
        let row: JSONValue = .object(["kind": .string(machine.ref.kind.rawValue), "id": .number(Double(machine.ref.id))])
        let sale = OnlineSettlement(id: "pm-sale-1", amount: 0, currency: "NOK", kind: "pm_sale", label: "Sold.",
                                    meta: .object(["kind": .string("equipmentOrVehicle"), "assets": .array([row]), "listingID": .string("L1")]))
        seller.bookOnlineSettlements([sale])
        XCTAssertNil(seller.state.holdings.record(machine.ref))

        var buyer = try BuildTestSupport.engine()
        buyer.receiveMarketMachine(tradeID: "T1", model: machine.model, kind: machine.ref.kind.rawValue, serverID: 900_001, ageYears: 2, price: 500)
        let purchase = OnlineSettlement(id: "pm-buy-1", amount: 0, currency: "NOK", kind: "pm_purchase", label: "Bought.",
                                        meta: .object(["kind": .string("equipmentOrVehicle"), "good": .string(machine.model), "tradeID": .string("T1"), "price": .number(500), "ageYears": .number(2),
                                                       "assetIDs": .array([.object(["kind": .string(machine.ref.kind.rawValue), "newID": .number(900_001)])])]))
        buyer.bookOnlineSettlements([purchase])
        let mine = buyer.state.holdings.held(by: buyer.state.playerOwner, kind: machine.ref.kind)
        XCTAssertEqual(mine.filter { $0.ref.id == 900_001 }.count, 1)
        XCTAssertEqual(mine.count, 1)
    }

    private func machineShop() throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 21)
        e.update { s, _, _ in Ledger.move(&s, 40_000_000, why: "Test funds") }
        guard case .success(let id) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID) else { throw SetupFailure("no company") }
        _ = e.quickSetup(companyID: id)
        return (e, id)
    }
}
