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
    func testServiceHoursFromAbroadAreNotSavedByAHarbourWarehouse() throws {
        var e = try BuildTestSupport.engine()
        let id = ScenarioTests.start(&e, "cafe")
        e.update { s, _, _ in SupplierBook.removeAll(&s, companyID: id) }
        func sign(_ good: String, price: Double) {
            e.update { s, _, _ in
                SupplierBook.put(&s, SupplierContract(id: s.makeID(), companyID: id, good: GoodID(rawValue: good), source: .seller(DeliveryRules.importSeller),
                                                      sellerName: "Import", unitPrice: price, unitsPerWeek: 10, startWeek: s.week, endWeek: s.week + 13))
            }
        }
        let code = try XCTUnwrap(e.state.company(id)).countryCode
        sign("accounting", price: 500)
        XCTAssertNil(e.warehouseReads().first { $0.countryCode == code }?.savers.first, "hours do not pass through a harbour")
        XCTAssertEqual(e.warehouseReads().first { $0.countryCode == code }?.weeklySaving, 0)
        sign("flour", price: 10)
        let read = try XCTUnwrap(e.warehouseReads().first { $0.countryCode == code })
        XCTAssertEqual(read.weeklyImports, 100, accuracy: 0.001)
        XCTAssertEqual(read.savers.map(\.goods.count), [1])
    }

    func testAFreeHarbourSiteCanTakeAWarehouseAndHasAPrice() throws {
        let e = try BuildTestSupport.engine()
        let site = try XCTUnwrap(e.freeHarbourSite())
        let place = try XCTUnwrap(e.cityMap()?.places.first { $0.id == site.placeID })
        XCTAssertEqual(place.place.area, .harbour)
        XCTAssertEqual(place.status, .free)
        XCTAssertTrue(place.place.isLandOnly)
        XCTAssertNil(place.refusal(building: .warehouse))
        XCTAssertEqual(site.price, place.price)
        XCTAssertGreaterThan(site.price, 0)
        XCTAssertEqual(site.countryCode, e.state.homeCountryCode)
    }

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

    func testTheFloorAreaLimitsWhatAWarehouseHoldsAndRentedOutSpaceComesOffIt() throws {
        var e = try BuildTestSupport.engine()
        let setup = try ProductionTestSupport.setup(&e)
        let building = try XCTUnwrap(e.state.storageBuilding(setup.farm))
        let ref = building.assetRef
        let area = e.state.floorArea(of: building, tuning: .bundled)
        XCTAssertGreaterThan(area.total, 0)
        XCTAssertEqual(area.rentedOut, 0)
        let catalogue = try XCTUnwrap(GoodsUse.catalogue)
        let open = e.state.warehouse(of: building, tuning: .bundled).capacity
        XCTAssertEqual(open, area.total * GameState.storageVolumePerSquareMetre, accuracy: 0.001)
        let placeID = "NO.oslo.quay"
        e.update { s, _, _ in s.setBuildingDetail(ref, BuildingDetail.cityPlace, .string(placeID)) }
        e.update { s, _, _ in DeliveryRules.setRentedOut(&s, [placeID: 250]) }
        XCTAssertEqual(e.state.warehouse(of: building, tuning: .bundled).capacity, (area.total - 250) * GameState.storageVolumePerSquareMetre, accuracy: 0.001)
        e.update { s, _, _ in DeliveryRules.setRentedOut(&s, [placeID: area.total + 1_000]) }
        let full = e.state.warehouse(of: building, tuning: .bundled)
        XCTAssertEqual(full.capacity, 0, "nobody can rent out more floor than there is")
        XCTAssertEqual(full.freeSpace(catalogue), 0)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
    }

    func testADeliveryFromAbroadCarriesItsOriginAndTheExchangeRateUsed() throws {
        var e = try BuildTestSupport.engine()
        let home = try XCTUnwrap(e.data.countries[e.state.homeCountryCode])
        let abroad = try XCTUnwrap(e.data.countries[home.code == "DE" ? "US" : "DE"])
        e.update { s, _, _ in
            var world = s.marketWorld
            var delivery = Delivery(buyer: s.playerOwner, good: GoodID(rawValue: "flour"), quantity: 10, fromCountryCode: abroad.code, toCountryCode: home.code, unitCost: 10, arrivesOnDay: s.marketToday + 3)
            delivery.exchangeRate = s.exchangeRate(from: abroad.code)
            world.deliveries = [delivery]
            s.marketWorld = world
        }
        let row = try XCTUnwrap(e.marketDeliveries().first)
        XCTAssertEqual(row.fromCountryCode, abroad.code)
        XCTAssertEqual(row.originCurrency, abroad.currencyCode)
        XCTAssertEqual(row.homeCurrency, home.currencyCode)
        XCTAssertEqual(try XCTUnwrap(row.exchangeRate), abroad.fx / home.fx, accuracy: 0.001)
        XCTAssertNil(e.state.exchangeRate(from: home.code), "a home delivery uses no exchange rate")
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
        e.update { s, _, _ in SupplierBook.removeAll(&s, companyID: id); s.appointManager(personID: 999_999, ofBusiness: id, monthlyWage: 0) }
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

    func testAFreeHarbourSiteSaysWhatTheWarehouseCostsToBuildAndKeep() throws {
        let e = try BuildTestSupport.engine()
        let site = try XCTUnwrap(e.freeHarbourSite())
        XCTAssertGreaterThan(site.buildPrice, 0)
        XCTAssertGreaterThan(site.monthlyUpkeep, 0)
    }
}
