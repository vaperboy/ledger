import XCTest
import GameCore
import Countries
import Finance
import Businesses
import Property
import Production
import PlayerMarket
@testable import Simulation

final class DeliveryTests: XCTestCase {
    func testSpeedIsKeptPerSupplierAndNormalIsNotStored() throws {
        var e = try BuildTestSupport.engine()
        XCTAssertEqual(DeliveryRules.speed(e.state, sellerID: "a"), .normal)
        e.setDeliverySpeed(sellerID: "a", .fast)
        XCTAssertEqual(DeliveryRules.speed(e.state, sellerID: "a"), .fast)
        XCTAssertEqual(DeliveryRules.speed(e.state, sellerID: "b"), .normal)
        e.setDeliverySpeed(sellerID: "a", .normal)
        XCTAssertNil(e.state.rest["dsp"])
    }

    func testFasterCostsMoreAndCheaperCostsLessAndTakesLonger() {
        let good = GoodID(rawValue: "flour")
        let fast = DeliveryRules.feePerUnit(good, price: 100, speed: .fast, imported: true)
        let cheap = DeliveryRules.feePerUnit(good, price: 100, speed: .cheap, imported: true)
        XCTAssertGreaterThan(fast, 0)
        XCTAssertLessThan(cheap, 0)
        XCTAssertEqual(DeliveryRules.feePerUnit(good, price: 100, speed: .normal, imported: true), 0)
        XCTAssertEqual(DeliveryRules.feePerUnit(good, price: 100, speed: .fast, imported: false), 0)
        XCTAssertLessThan(DeliveryRules.days(.fast, imported: true), DeliveryRules.days(.normal, imported: true))
        XCTAssertLessThan(DeliveryRules.days(.normal, imported: true), DeliveryRules.days(.cheap, imported: true))
    }

    func testAWarehouseAtTheHarbourMakesImportsCheaperInThatCountry() throws {
        var e = try BuildTestSupport.engine()
        let code = e.state.homeCountryCode
        XCTAssertEqual(DeliveryRules.importFactor(e.state, countryCode: code), 1)
        let profile = try XCTUnwrap(e.cityProfile())
        let harbour = try XCTUnwrap(e.cityMap()?.places.first { $0.place.area == .harbour })
        let ref = BuildTestSupport.addBuilding(&e, kind: .warehouse)
        e.refreshImportWarehouses()
        XCTAssertEqual(DeliveryRules.importFactor(e.state, countryCode: code), 1)
        e.update { s, _, _ in s.setBuildingDetail(ref, BuildingDetail.cityPlace, .string(harbour.place.id)) }
        e.refreshImportWarehouses()
        XCTAssertEqual(profile.countryCode, code)
        XCTAssertLessThan(DeliveryRules.importFactor(e.state, countryCode: code), 1)
        XCTAssertEqual(e.warehouseReads().first { $0.countryCode == code }?.ownBuildingIDs, [ref.id])
    }

    func testRentedSpaceGivesTheSameSaving() throws {
        var e = try BuildTestSupport.engine()
        e.applyRentedWarehouseSpace(countryCodes: ["UK"])
        XCTAssertLessThan(DeliveryRules.importFactor(e.state, countryCode: "UK"), 1)
        e.applyRentedWarehouseSpace(countryCodes: [])
        XCTAssertEqual(DeliveryRules.importFactor(e.state, countryCode: "UK"), 1)
    }

    func testImportedFreshGoodsPleaseCustomersLess() throws {
        var e = try BuildTestSupport.engine()
        let id = ScenarioTests.start(&e, "cafe")
        XCTAssertEqual(LocalGoods.qualityChange(e.state, try XCTUnwrap(e.state.company(id))), -LocalGoods.importedMost)
        func sign(_ good: String, from seller: String) {
            e.update { s, _, _ in
                SupplierBook.put(&s, SupplierContract(id: s.makeID(), companyID: id, good: GoodID(rawValue: good), source: .seller(seller),
                                                      sellerName: seller, unitPrice: 1, unitsPerWeek: 5, startWeek: s.week, endWeek: s.week + 13))
            }
        }
        e.update { s, _, _ in SupplierBook.removeAll(&s, companyID: id) }
        sign("bread", from: "local-baker")
        XCTAssertEqual(LocalGoods.qualityChange(e.state, try XCTUnwrap(e.state.company(id))), 0)
        sign("milk", from: DeliveryRules.importSeller)
        XCTAssertEqual(LocalGoods.qualityChange(e.state, try XCTUnwrap(e.state.company(id))), -LocalGoods.importedMost / 2)
    }

    func testMovingOwnGoodsBetweenCountriesCostsFreight() throws {
        var e = try BuildTestSupport.engine()
        e.update { s, data, _ in
            let regions = MarketCatalog(state: s, data: data).regions
            s.addMarketStock(owner: s.playerOwner, good: GoodID(rawValue: "flour"), quantity: 100, unitCost: 10, countryCode: "JP")
            XCTAssertGreaterThan(s.ownCarriage(good: GoodID(rawValue: "flour"), quantity: 100, to: "UK", regions: regions), 0)
            XCTAssertEqual(s.ownCarriage(good: GoodID(rawValue: "flour"), quantity: 100, to: "JP", regions: regions), 0)
        }
    }

    func testAWholesaleImportPaysTheFreightAndDutyTableAndNoMarkup() throws {
        let table = TradeRoutes.table
        for good in [GoodID(rawValue: "flour"), GoodID(rawValue: "cement"), GoodID(rawValue: "furniture")] {
            let volume = try XCTUnwrap(GoodsMarket.good(good)).volume
            let kind = try XCTUnwrap(GoodsMarket.rules.kinds[try XCTUnwrap(GoodsMarket.good(good)).kind.rawValue])
            let expected = 1_000 + table.freight(volume: volume, price: 1_000, distance: "regional") + table.customs(priceClass: kind, price: 1_000, distance: "regional")
            XCTAssertEqual(GoodsMarket.importPrice(record: .null, good, countryCode: "NO", listPrice: 1_000), expected, accuracy: 0.001, good.rawValue)
            let parts = DeliveryRules.importParts(good, price: expected)
            XCTAssertEqual(parts.goods, 1_000, accuracy: 0.02, good.rawValue)
            XCTAssertEqual(parts.goods + parts.freight + parts.customs, expected, accuracy: 0.02, good.rawValue)
        }
        XCTAssertEqual(GoodsMarket.landedPrice(GoodID(rawValue: "power"), 100), 100, "a service is not carried or taxed at the border")
    }

    func testLocalFreshGoodsBringExtraSalesAndImportsPleaseLess() throws {
        var e = try BuildTestSupport.engine()
        let id = ScenarioTests.start(&e, "cafe")
        e.update { s, _, _ in SupplierBook.removeAll(&s, companyID: id) }
        let coffee = GoodID(rawValue: "coffee")
        let read = try XCTUnwrap(e.localImport(companyID: id, good: coffee))
        XCTAssertGreaterThan(read.qualityLoss, 0)
        XCTAssertGreaterThan(read.localExtraSales, 0)
        let price = try XCTUnwrap(e.localImport(companyID: id, good: GoodID(rawValue: "paper")))
        XCTAssertEqual(price.qualityLoss, 0, "paper is not fresh food or a craft")
        XCTAssertEqual(price.localExtraSales, 0)
    }

    func testImportPriceSplitsIntoGoodsFreightAndCustoms() throws {
        let parts = DeliveryRules.importParts(GoodID(rawValue: "flour"), price: 1000)
        XCTAssertEqual(parts.goods + parts.freight + parts.customs, 1000, accuracy: 0.02)
        XCTAssertGreaterThan(parts.freight, 0)
        XCTAssertGreaterThan(parts.customs, 0)
        let cheap = DeliveryRules.carriagePerUnit(GoodID(rawValue: "flour"), price: 1000, speed: .cheap, imported: true)
        let normal = DeliveryRules.carriagePerUnit(GoodID(rawValue: "flour"), price: 1000, speed: .normal, imported: true)
        let fast = DeliveryRules.carriagePerUnit(GoodID(rawValue: "flour"), price: 1000, speed: .fast, imported: true)
        XCTAssertLessThan(cheap, normal)
        XCTAssertLessThan(normal, fast)
    }

    func testTheChosenDeliverySpeedSetsThePricePaidAndTheDayItArrives() throws {
        var e = try BuildTestSupport.engine()
        let id = ScenarioTests.start(&e, "cafe")
        e.update { s, _, _ in SupplierBook.removeAll(&s, companyID: id) }
        let good = GoodID(rawValue: "flour")
        let seller = MarketFiller.owner.computerID
        func buy(_ speed: DeliverySpeed) -> (paid: Double, days: Int) {
            var copy = e
            copy.setDeliverySpeed(sellerID: seller, speed)
            let cash = copy.state.cash
            let before = copy.state.marketWorld.deliveries.count
            XCTAssertEqual(copy.supplierOrderOnce(companyID: id, good: good, sellerID: seller, quantity: 100), .done)
            let sent = copy.state.marketWorld.deliveries.dropFirst(before).first
            return (cash - copy.state.cash, sent.map { $0.arrivesOnDay - copy.state.marketToday } ?? 0)
        }
        let normal = buy(.normal), fast = buy(.fast), cheap = buy(.cheap)
        XCTAssertGreaterThan(normal.paid, 0)
        let unit = normal.paid / 100
        XCTAssertEqual(fast.paid - normal.paid, 100 * DeliveryRules.feePerUnit(good, price: unit, speed: .fast, imported: true), accuracy: 1)
        XCTAssertEqual(cheap.paid - normal.paid, 100 * DeliveryRules.feePerUnit(good, price: unit, speed: .cheap, imported: true), accuracy: 1)
        XCTAssertGreaterThan(fast.paid, normal.paid)
        XCTAssertLessThan(cheap.paid, normal.paid)
        XCTAssertEqual(normal.days, DeliveryRules.days(.normal, imported: true))
        XCTAssertEqual(fast.days, DeliveryRules.days(.fast, imported: true))
        XCTAssertEqual(cheap.days, DeliveryRules.days(.cheap, imported: true))
    }
}
