import XCTest
import GameCore
import Countries
import Finance
import Businesses
import PlayerMarket
@testable import Simulation

final class SupplierRealSellersTests: XCTestCase {
    private let government = ComputerLandlords.governmentImportsName
    private let flour = GoodID(rawValue: "flour")

    private func cafe(seed: Int = 61, country: String = "UK") throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: country, playerName: "T", seed: seed, computerPlayers: .full)
        e.update { s, _, _ in Ledger.move(&s, 2_000_000, why: "Test funds"); s.rest["ldr"] = nil }
        let id = ScenarioTests.start(&e, "cafe")
        _ = e.openCompany(companyID: id)
        e.update { s, _, _ in if let i = s.companyIndex(id) { s.companies[i].status = .open } }
        return (e, id)
    }

    private func emptyShelves(_ e: inout GameEngine) {
        e.update { s, _, _ in
            for r in s.holdings.held(by: s.playerOwner, kind: .stockLot) where r.detail[MarketStockDetail.quantity] != nil { _ = try? s.holdings.remove(r.ref) }
        }
    }

    private func quote(_ good: GoodID, _ country: String, price: Double, importPrice: Double) -> GoodsMarketQuote {
        GoodsMarketQuote(good: good, countryCode: country, price: price, demand: 10, supply: 10, importPrice: importPrice)
    }

    private func firstGood(_ e: GameEngine, _ id: Int) throws -> GoodID {
        try XCTUnwrap(e.supplierGoods(companyID: id).first { !$0.isService }?.good)
    }

    func testOnlyTheGovernmentImportAndRealPlayersSellAnyGoodInAnyCountry() throws {
        let countries = try CountryBook.bundled().countries.map(\.code)
        for code in countries {
            var e = try GameEngine.newTestGame(countryCode: code, playerName: "T", seed: 3, computerPlayers: .full)
            e.update { s, data, _ in
                Ledger.move(&s, 50_000_000, why: "Test funds"); s.rest["ldr"] = nil
                var world = s.marketWorld
                let catalog = MarketCatalog(state: s, data: data)
                s.ensureComputerPlayers(world: &world, catalog: catalog)
                for profile in s.computerProfiles(catalog: catalog) where profile.homeCountryCode == code { s.runComputerPlayer(profile, world: &world, catalog: catalog) }
                for profile in s.computerProfiles(catalog: catalog) where profile.homeCountryCode == code {
                    if let good = catalog.essentialGoods.first {
                        s.addMarketStock(owner: profile.owner, good: good, quantity: 50, unitCost: 1, countryCode: code)
                        _ = s.marketList(ListingRequest(seller: profile.owner, kind: .goods, countryCode: code, good: good, quantity: 10, unitPrice: catalog.goodBase(good, countryCode: code) ?? 1),
                                         world: &world, catalog: catalog, countsListedGoods: false)
                        break
                    }
                }
                s.refreshImportOffers(world: &world, catalog: catalog, onlyCountry: code)
                s.marketWorld = world
            }
            let strangers = e.marketListings(kind: .goods, countryCode: code).filter { $0.sellerName != government }.map(\.sellerName)
            XCTAssertEqual(strangers, [], code)
            for trade in e.data.catalog.trades.keys.sorted() {
                let id = ScenarioTests.start(&e, trade)
                guard id != 0, let co = e.state.company(id) else { continue }
                e.update { s, _, _ in if let i = s.companyIndex(id) { s.companies[i].status = .open } }
                for row in e.supplierGoods(companyID: id) {
                    for offer in e.supplierOffers(companyID: id, good: row.good) where offer.source != .ownCompany {
                        XCTAssertEqual(offer.sellerID, DeliveryRules.importSeller, "\(code) \(co.type) \(row.good.rawValue) \(offer.sellerName)")
                        XCTAssertEqual(offer.sellerName, government, "\(code) \(co.type) \(row.good.rawValue)")
                    }
                }
                e.supplierPickCheapest(companyID: id)
                for c in SupplierBook.contracts(e.state, companyID: id) where !c.isOwn && c.sellerID?.hasPrefix(GameState.externalPrefix) == false {
                    XCTAssertEqual(c.sellerID, DeliveryRules.importSeller, "\(code) \(co.type)")
                    XCTAssertEqual(c.sellerName, government, "\(code) \(co.type)")
                }
            }
        }
    }

    func testTheImportPriceShownIsTheServersAndIsWhatIsTaken() throws {
        for drift in [1.0, 1.4] {
            var (e, id) = try cafe()
            let good = try firstGood(e, id)
            e.update { s, _, _ in s.exchangeRates.values["NO"] = drift }
            e.applySharedGoodsPrices([quote(good, "UK", price: 40, importPrice: 61.5)], quotedAt: 1000)
            XCTAssertEqual(e.sharedGoodsPricesAt, 1000)
            let offer = try XCTUnwrap(e.supplierOffers(companyID: id, good: good).first { $0.source == .government })
            XCTAssertEqual(offer.listedPrice, 61.5, accuracy: 0.001)
            XCTAssertEqual(e.importQuote(good, quantity: 3, countryCode: "UK")?.unitPrice ?? 0, 61.5, accuracy: 0.001)
            emptyShelves(&e)
            _ = e.supplierChoose(companyID: id, good: good, sellerID: offer.sellerID)
            let before = e.state.cash
            XCTAssertEqual(e.supplierOrderOnce(companyID: id, good: good, sellerID: offer.sellerID, quantity: 20), .done)
            XCTAssertEqual(before - e.state.cash, 61.5 * 20, accuracy: 0.02, "drift \(drift)")
        }
    }

    func testTheImportIsAlwaysDearerThanTheMarketPrice() throws {
        var (e, id) = try cafe()
        let good = try firstGood(e, id)
        e.applySharedGoodsPrices([quote(good, "UK", price: 40, importPrice: 12)], quotedAt: 1)
        let offer = try XCTUnwrap(e.supplierOffers(companyID: id, good: good).first { $0.source == .government })
        XCTAssertGreaterThan(offer.listedPrice, 40)
    }

    func testAGoodTheServerNeverPricedCannotBeOrderedAtAGuess() throws {
        var (e, id) = try cafe()
        let goods = e.supplierGoods(companyID: id).filter { !$0.isService }.map(\.good)
        let priced = try XCTUnwrap(goods.first)
        let unpriced = try XCTUnwrap(goods.dropFirst().first)
        e.applySharedGoodsPrices([quote(priced, "UK", price: 40, importPrice: 61.5)], quotedAt: 1)
        XCTAssertTrue(e.supplierOffers(companyID: id, good: unpriced).filter { $0.source == .government }.isEmpty)
        XCTAssertNil(e.importQuote(unpriced, quantity: 1, countryCode: "UK"))
        let before = e.state.cash
        if case .signed = e.supplierChoose(companyID: id, good: unpriced, sellerID: DeliveryRules.importSeller) { XCTFail("signed at an invented price") }
        XCTAssertEqual(e.state.cash, before)
    }

    func testAnOldDealWithAnInventedSupplierBecomesAGovernmentImportDeal() throws {
        var (e, id) = try cafe()
        let good = try firstGood(e, id)
        e.supplierPickCheapest(companyID: id)
        var old = try XCTUnwrap(SupplierBook.contracts(e.state, companyID: id, good: good).first)
        old.source = .seller("cp-UK-3")
        old.sellerName = "Harbour Supply"
        old.delivered = 77
        old.spent = 1234
        e.update { s, _, _ in SupplierBook.put(&s, old) }
        let cash = e.state.cash
        let stock = e.state.marketStockQuantity(of: e.state.playerOwner, good: good, countryCode: "UK", forBusiness: id)
        let now = try XCTUnwrap(SupplierBook.contracts(e.state, companyID: id, good: good).first)
        XCTAssertEqual(now.sellerID, DeliveryRules.importSeller)
        XCTAssertEqual(now.sellerName, government)
        XCTAssertEqual(now.delivered, 77)
        XCTAssertEqual(now.spent, 1234)
        XCTAssertEqual(now.unitsPerWeek, old.unitsPerWeek)
        XCTAssertEqual(e.state.cash, cash)
        XCTAssertEqual(e.state.marketStockQuantity(of: e.state.playerOwner, good: good, countryCode: "UK", forBusiness: id), stock)
    }

    private func deal(_ id: Int, _ good: GoodID, missed: Int = 0) -> SupplyDealTerm {
        SupplyDealTerm(dealID: "d1", companyID: id, good: good, quantity: 50, unitPrice: 9, currency: "GBP", sellerName: "Ola Nordmann", missed: missed)
    }

    func testADealWithAPlayerIsTheSupplierAndTheImportCoversAMissWithOneMessage() throws {
        var (e, id) = try cafe()
        let good = try firstGood(e, id)
        e.supplierPickCheapest(companyID: id)
        e.mirrorSupplyDeals([deal(id, good)])
        let held = try XCTUnwrap(SupplierBook.contracts(e.state, companyID: id, good: good).first)
        XCTAssertEqual(held.sellerID, "pd-d1")
        XCTAssertEqual(held.sellerName, "Ola Nordmann")
        emptyShelves(&e)
        let cash = e.state.cash
        let ordered = e.orderSupply(companyID: id, good: good)
        XCTAssertNil(ordered.refusal)
        XCTAssertGreaterThan(ordered.units, 0)
        XCTAssertEqual(cash - e.state.cash, ordered.paid, accuracy: 0.02)
        XCTAssertEqual(SupplierBook.contracts(e.state, companyID: id, good: good).first?.sellerID, "pd-d1")
        let messages = e.state.messages.count
        e.mirrorSupplyDeals([deal(id, good, missed: 1)])
        e.mirrorSupplyDeals([deal(id, good, missed: 2)])
        e.mirrorSupplyDeals([])
        e.mirrorSupplyDeals([])
        XCTAssertEqual(e.state.messages.count, messages + 1)
        XCTAssertEqual(SupplierBook.contracts(e.state, companyID: id, good: good).first?.sellerID, DeliveryRules.importSeller)
    }

    func testAnotherSellerCannotReplaceALiveDealByAccident() throws {
        var (e, id) = try cafe()
        let good = try firstGood(e, id)
        e.mirrorSupplyDeals([deal(id, good)])
        if case .signed = e.supplierChoose(companyID: id, good: good, sellerID: DeliveryRules.importSeller) { XCTFail("replaced a live deal") }
        XCTAssertTrue(e.supplierEnd(companyID: id, good: good, sellerID: "pd-d1").isRefused)
    }

    func testAPlayersGoodsAreOfferedAsThatPlayer() throws {
        var (e, id) = try cafe()
        let good = try firstGood(e, id)
        let listing = ServerGoodsListing(serverID: "s1", sellerName: "Ola Nordmann", mine: false, countryCode: "UK", good: good.rawValue, quantity: 40, unitPrice: 3, daysLeft: 5)
        e.mirrorServerGoods([listing])
        XCTAssertFalse(e.supplierOffers(companyID: id, good: good).contains { $0.source == .otherPlayer }, "offered before the server can take a deal")
        e.setPlayerDealsOpen(true)
        var computer = listing
        computer.serverID = "s2"; computer.sellerName = "Nordic Supply"; computer.computer = true
        e.mirrorServerGoods([listing, computer])
        XCTAssertEqual(e.supplierOffers(companyID: id, good: good).filter { $0.source == .otherPlayer }.map(\.sellerName), ["Ola Nordmann"])
        XCTAssertFalse(e.marketListings(kind: .goods, countryCode: "UK").contains { $0.sellerName == "Nordic Supply" })
        let offer = try XCTUnwrap(e.supplierOffers(companyID: id, good: good).first { $0.source == .otherPlayer })
        XCTAssertEqual(offer.sellerName, "Ola Nordmann")
        XCTAssertEqual(offer.listedPrice, 3, accuracy: 0.001)
        XCTAssertEqual(e.supplierServerListing(sellerID: offer.sellerID), "s1")
        XCTAssertEqual(e.supplierProfile(sellerID: offer.sellerID, good: good)?.name, "Ola Nordmann")
        let cash = e.state.cash
        if case .signed = e.supplierChoose(companyID: id, good: good, sellerID: offer.sellerID) { XCTFail("signed on the phone") }
        XCTAssertEqual(e.state.cash, cash)
    }
}

final class SupplierWarehouseKeptTests: XCTestCase {
    func testAPlayerWithRentedSpaceKeepsTheSavingAndStillSeesTheWarehouse() throws {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 61, computerPlayers: .full)
        XCTAssertFalse(e.hasWarehouse)
        let good = GoodID(rawValue: "flour")
        let dear = try XCTUnwrap(e.importQuote(good, quantity: 1, countryCode: "UK")).unitPrice
        e.update { s, _, _ in Ledger.move(&s, 100_000, why: "Test funds") }
        let cash = e.state.cash
        e.applyRentedWarehouseSpace(countryCodes: ["UK"])
        XCTAssertTrue(e.hasWarehouse)
        XCTAssertEqual(e.state.cash, cash)
        XCTAssertLessThan(DeliveryRules.importFactor(e.state, countryCode: "UK"), 1)
        XCTAssertGreaterThan(dear, 0)
        e.applyRentedWarehouseSpace(countryCodes: [], rentedOutM2: ["UK.1": 250])
        XCTAssertTrue(e.hasWarehouse)
    }
}
