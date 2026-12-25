import XCTest
import GameCore
import Finance
import Countries
import PlayerMarket
import Production
import SaveSystem
@testable import Businesses
@testable import Simulation

final class ServicesSuppliersTests: XCTestCase {
    private let filler = DeliveryRules.importSeller
    private let accounting = GoodID(rawValue: "accounting")

    private func game(trades: [String] = ["cafe"], country: String = "NO") throws -> (GameEngine, [Int]) {
        var e = try GameEngine.newTestGame(countryCode: country, playerName: "T", seed: 61, computerPlayers: .full)
        e.update { s, _, _ in Ledger.move(&s, 2_000_000_000, why: "Test funds"); s.rest["ldr"] = nil }
        var ids: [Int] = []
        for trade in trades {
            let id = ScenarioTests.start(&e, trade)
            _ = e.openCompany(companyID: id)
            e.update { s, _, _ in if let i = s.companyIndex(id) { s.companies[i].status = .open } }
            ids.append(id)
        }
        e.update { s, d, _ in
            var world = s.marketWorld
            let catalog = MarketCatalog(state: s, data: d)
            s.ensureComputerPlayers(world: &world, catalog: catalog)
            s.refreshImportOffers(world: &world, catalog: catalog, onlyCountry: country)
            s.marketWorld = world
            PlayerMarketWeek.run(&s, data: d)
        }
        return (e, ids)
    }

    private func serviceLots(_ s: GameState) -> [HoldingRecord] {
        s.holdings.held(by: s.playerOwner, kind: .stockLot).filter {
            GoodsMarket.good(GoodID(rawValue: $0.detail[MarketStockDetail.good]?.string ?? ""))?.kind == .service
        }
    }

    func testNoTwoSuppliersOfAGoodShareANameAndOnlyTheImporterIsTheGovernment() throws {
        let (e, ids) = try game()
        var traders = 0
        for row in e.supplierGoods(companyID: ids[0]) {
            let offers = e.supplierOffers(companyID: ids[0], good: row.good)
            XCTAssertEqual(Set(offers.map(\.sellerName)).count, offers.count, "\(row.good.rawValue): \(offers.map(\.sellerName))")
            for offer in offers where offer.sellerID != filler && offer.source != .ownCompany {
                traders += 1
                XCTAssertEqual(offer.source, .otherPlayer, offer.sellerID)
                XCTAssertFalse(offer.sellerName.hasPrefix("Government"), offer.sellerName)
            }
            XCTAssertLessThanOrEqual(offers.filter { $0.source == .government }.count, 1)
        }
        XCTAssertGreaterThan(traders, 0)
    }

    func testHoursHaveNoPlaceNoDistanceAndNoDelivery() throws {
        let (e, ids) = try game()
        let offers = e.supplierOffers(companyID: ids[0], good: accounting)
        XCTAssertFalse(offers.isEmpty)
        XCTAssertTrue(e.supplierHauls(companyID: ids[0], good: accounting).isEmpty)
        for offer in offers {
            XCTAssertEqual(offer.deliveryDays, 0)
            XCTAssertTrue(e.deliveryOptions(companyID: ids[0], good: accounting, sellerID: offer.sellerID).isEmpty)
        }
    }

    func testImportedMeansThePortImporterAndEveryOtherSellerIsLocal() throws {
        let (e, ids) = try game()
        var checked = 0
        for row in e.supplierGoods(companyID: ids[0]) {
            let offers = e.supplierOffers(companyID: ids[0], good: row.good)
            guard offers.contains(where: { $0.sellerID == filler }), offers.filter({ $0.sellerID != filler }).count >= 1,
                  let read = e.localImport(companyID: ids[0], good: row.good) else { continue }
            checked += 1
            XCTAssertEqual(read.importSellerID, filler, row.good.rawValue)
            XCTAssertNotNil(read.localSellerID, row.good.rawValue)
            XCTAssertNotEqual(read.localSellerID, filler, row.good.rawValue)
        }
        XCTAssertGreaterThan(checked, 0)
    }

    func testAWeeklyOrderUnderAPackIsPricedEachAndSaysPieces() throws {
        let (e, ids) = try game()
        var small = 0
        for row in e.supplierGoods(companyID: ids[0]) {
            for offer in e.supplierOffers(companyID: ids[0], good: row.good) {
                XCTAssertFalse(offer.packName.contains("pcs"), offer.packName)
                guard offer.weeklyOrder < 10, row.unitName == "pcs" || row.unitName == "h" else { continue }
                small += 1
                XCTAssertEqual(offer.packUnits, 1, "\(row.good.rawValue) \(offer.weeklyOrder)")
            }
        }
        XCTAssertGreaterThan(small, 0)
    }

    func testASellerInYourOwnTownHasADistanceEvenWithoutAPlaceOfYourOwn() throws {
        var (e, ids) = try game()
        e.update { s, _, _ in
            if let ref = s.premisesRecord(ofBusiness: ids[0])?.ref { _ = try? s.holdings.remove(ref) }
        }
        var sameCity = 0
        for row in e.supplierGoods(companyID: ids[0]) where !row.isService {
            for haul in e.supplierHauls(companyID: ids[0], good: row.good).values where haul.range == .sameCity {
                sameCity += 1
                XCTAssertNotNil(haul.metres, "\(row.good.rawValue) \(haul.sellerID)")
            }
        }
        XCTAssertGreaterThan(sameCity, 0)
    }

    func testHoursNeverShowAsSuppliesThatRunOut() throws {
        let (e, ids) = try game(trades: ["cafe", "tutoring"])
        for id in ids {
            let supplies = e.stockOutlook(companyID: id, supplies: true).filter { $0.kind == .supply }
            for row in supplies {
                XCTAssertNotEqual(GoodsMarket.good(GoodID(rawValue: String(row.id.dropFirst("supply.".count))))?.kind, .service, row.name)
            }
        }
    }

    func testHoursArePaidAsTheyAreUsedAndNeverStocked() throws {
        var (e, ids) = try game()
        e.update { s, d, _ in GameEngine.pickCheapest(&s, data: d, companyID: ids[0]) }
        e.update { s, d, _ in SupplierRestock.run(&s, companyIndex: s.companyIndex(ids[0])!, data: d) }
        XCTAssertTrue(serviceLots(e.state).isEmpty, "bought hours went on a shelf")
        for _ in 0..<15 { _ = e.nextDay() }
        XCTAssertTrue(serviceLots(e.state).isEmpty)
        let contract = try XCTUnwrap(SupplierBook.contracts(e.state, companyID: ids[0], good: accounting).first)
        XCTAssertGreaterThan(contract.spent, 0)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
        XCTAssertFalse(e.supplierOrderOnce(companyID: ids[0], good: accounting, sellerID: filler, quantity: 3) == .done)
        XCTAssertTrue(serviceLots(e.state).isEmpty)
    }

    func testTheWarehouseSavesNothingOnHours() throws {
        var (e, ids) = try game()
        guard case .signed = e.supplierChoose(companyID: ids[0], good: accounting, sellerID: filler) else { return XCTFail("not signed") }
        e.update { s, _, _ in
            for c in SupplierBook.contracts(s, companyID: ids[0]) where c.good != accounting { SupplierBook.remove(&s, companyID: ids[0], good: c.good, key: c.key) }
        }
        let read = try XCTUnwrap(e.warehouseReads().first { $0.countryCode == "NO" })
        XCTAssertEqual(read.weeklyImports, 0)
        XCTAssertEqual(read.weeklySaving, 0)
        XCTAssertTrue(read.savers.isEmpty, "\(read.savers.map(\.goods))")
    }

    func testEveryTraderHasItsOwnNamePlaceAndCharacter() throws {
        let (e, ids) = try game()
        for offer in e.supplierOffers(companyID: ids[0], good: accounting) where offer.source == .otherPlayer {
            XCTAssertFalse(offer.character.isEmpty)
            let profile = try XCTUnwrap(e.supplierProfile(sellerID: offer.sellerID, good: accounting))
            XCTAssertEqual(profile.name, offer.sellerName)
            XCTAssertFalse(profile.cityName.isEmpty)
            XCTAssertEqual(profile.source, .otherPlayer)
        }
        XCTAssertEqual(e.supplierProfile(sellerID: filler, good: accounting)?.name, "Government help desk")
        XCTAssertEqual(e.supplierProfile(sellerID: filler, good: GoodID(rawValue: "flour"))?.name, "Government imports")
    }

    func testTheContractSaysHowMuchAWeekAndWhatItCosts() throws {
        var (e, ids) = try game()
        let bread = GoodID(rawValue: "bread")
        guard case .signed = e.supplierChoose(companyID: ids[0], good: bread, sellerID: filler),
              case .signed = e.supplierChoose(companyID: ids[0], good: accounting, sellerID: filler) else { return XCTFail("not signed") }
        let goods = e.supplierGoods(companyID: ids[0])
        let stock = try XCTUnwrap(goods.first { $0.good == bread }?.contracts.first)
        XCTAssertEqual(stock.amountText, "\(stock.unitsPerWeek) pieces")
        XCTAssertEqual(stock.weeklyCost, stock.priceAfterGroup * Double(stock.unitsPerWeek), accuracy: 0.01)
        let help = try XCTUnwrap(goods.first { $0.good == accounting }?.contracts.first)
        XCTAssertTrue(help.isService)
        XCTAssertTrue(help.amountText.hasSuffix("hour") || help.amountText.hasSuffix("hours"), help.amountText)
        XCTAssertGreaterThan(help.weeklyCost, 0)
    }

    func testAShortHistoryDrawsNoChartAndALongOneSaysItIsWeekly() {
        XCTAssertTrue(SalesHistoryRead(series: []).points.isEmpty)
        XCTAssertTrue(SalesHistoryRead(series: [5]).points.isEmpty)
        XCTAssertNil(SalesHistoryRead(series: [5]).note)
        let long = SalesHistoryRead(series: (1...20).map(Double.init))
        XCTAssertEqual(long.points.count, 12)
        XCTAssertEqual(long.note, "Line: the last 12 weeks, week by week")
    }

    func testAServiceUnderOneADayIsCountedByTheWeekAndNotCalledService() {
        XCTAssertEqual(SalesWords.pace(weeklyUnits: 0.7, numbers: .continental), "about 1 a week")
        XCTAssertEqual(SalesWords.pace(weeklyUnits: 0.2, numbers: .continental), "less than 1 a week")
        XCTAssertEqual(SalesWords.pace(weeklyUnits: 21, numbers: .continental), "3 a day")
        XCTAssertNil(SalesWords.pace(weeklyUnits: 0, numbers: .continental))
        XCTAssertNil(SalesWords.status("Service", isService: true))
        XCTAssertEqual(SalesWords.status("On sale", isService: true), "On sale")
    }

    func testOnlyASignedOutPlayerIsToldToSignIn() {
        XCTAssertTrue(ServerFeatureProblem.signIn.line.contains("Sign in"))
        XCTAssertFalse(ServerFeatureProblem.missing.line.contains("Sign in"))
        XCTAssertFalse(ServerFeatureProblem.failed.line.contains("Sign in"))
    }

    func testNoTradeInTheCatalogueStocksRunsOutOfOrIsStoppedByBoughtHours() throws {
        var (e, _) = try game(trades: [])
        var stands: [(trade: String, id: Int)] = []
        let country = try XCTUnwrap(e.data.countries["NO"])
        let city = try XCTUnwrap(country.startCity?.id)
        e.update { s, d, _ in
            for trade in d.catalog.all {
                let id = s.makeID()
                s.companies.append(Company(raw: ["id": .number(Double(id)), "name": .string(trade.id), "type": .string(trade.id), "country": .string("NO"),
                                                 "city": .string(city), "st": .string("open"), "size": 1]))
                stands.append((trade.id, id))
            }
        }
        XCTAssertGreaterThan(stands.count, 50)
        var helped = 0
        for (trade, id) in stands {
            XCTAssertFalse(GoodsUse.plan(trade)?.weights.contains { ServiceHelp.isService($0.good) } == true, "\(trade) could not sell without bought hours")
            e.update { s, d, _ in GameEngine.pickCheapest(&s, data: d, companyID: id) }
            for row in e.stockOutlook(companyID: id, supplies: true) where row.kind == .supply {
                XCTAssertFalse(ServiceHelp.isService(GoodID(rawValue: String(row.id.dropFirst("supply.".count)))), "\(trade): \(row.name)")
            }
            for line in e.supplyOutlook(companyID: id)?.lines ?? [] { XCTAssertFalse(ServiceHelp.isService(line.good), "\(trade): \(line.name)") }
            let bought = e.supplierGoods(companyID: id).filter(\.isService)
            let help = e.boughtInHelp(companyID: id)
            XCTAssertEqual(help == nil, bought.isEmpty, trade)
            if let help {
                helped += 1
                XCTAssertGreaterThan(help.monthly, 0, trade)
                XCTAssertFalse(help.providers.isEmpty, trade)
                XCTAssertEqual(Set(help.goods), Set(bought.map(\.good)), trade)
            }
            for row in bought { e.useHelp(companyID: id, good: row.good, units: Double(row.weeklyUnits)) }
        }
        XCTAssertGreaterThan(helped, 50)
        XCTAssertTrue(serviceLots(e.state).isEmpty)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
    }

    func testAnOldSaveWithHoursInStockGetsTheirValueBackOnce() throws {
        let url = try XCTUnwrap(Bundle.module.url(forResource: "save_native_v26_hours", withExtension: "ledgersave", subdirectory: "Golden"))
        let file = try XCTUnwrap(JSONDecoder().decode(JSONValue.self, from: Data(contentsOf: url)).object)
        let raw = try XCTUnwrap(file["state"])
        let before = try JSONDecoder().decode(GameState.self, from: JSONEncoder().encode(raw))
        let lots = serviceLots(before)
        XCTAssertFalse(lots.isEmpty, "the fixture must hold hours as stock")
        let value = lots.reduce(0) { $0 + ($1.detail[MarketStockDetail.quantity]?.double ?? 0) * ($1.detail[MarketStockDetail.unitCost]?.double ?? 0) }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("ledger-hours-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = try SaveStore(directory: dir)
        try Data(contentsOf: url).write(to: dir.appendingPathComponent("current.ledgersave"))
        let loaded = try store.load()
        XCTAssertTrue(serviceLots(loaded).isEmpty)
        XCTAssertEqual(loaded.cash - before.cash, value, accuracy: 0.05)
        let stockBefore = before.companies.reduce(0) { $0 + $1.inventory }
        let stockAfter = loaded.companies.reduce(0) { $0 + $1.inventory }
        XCTAssertEqual(stockBefore - stockAfter, min(value, stockBefore), accuracy: 0.05)
        XCTAssertEqual(Ledger.gaps(loaded).count, Ledger.gaps(before).count)
        try store.save(loaded, summary: store.summary(of: loaded, trades: try TradeCatalog.bundled()))
        XCTAssertEqual(try store.load().cash, loaded.cash, accuracy: 0.001)
    }
}
