import XCTest
import GameCore
import Finance
import Businesses
import PlayerMarket
import Production
@testable import Simulation

final class SupplierContractTests: XCTestCase {
    private func game(trades: [String] = ["cafe"]) throws -> (GameEngine, [Int]) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 61, computerPlayers: .full)
        e.update { s, _, _ in Ledger.move(&s, 2_000_000_000, why: "Test funds"); s.rest["ldr"] = nil }
        var ids: [Int] = []
        for trade in trades {
            let id = ScenarioTests.start(&e, trade)
            _ = e.openCompany(companyID: id)
            e.update { s, _, _ in if let i = s.companyIndex(id) { s.companies[i].status = .open } }
            ids.append(id)
        }
        return (e, ids)
    }

    private func emptyStock(_ e: inout GameEngine) {
        e.update { s, _, _ in
            for r in s.holdings.held(by: s.playerOwner, kind: .stockLot) where r.detail[MarketStockDetail.quantity] != nil { _ = try? s.holdings.remove(r.ref) }
        }
    }

    private func firstOffer(_ e: GameEngine, _ id: Int) throws -> (good: GoodID, offer: SupplierOffer) {
        for row in e.supplierGoods(companyID: id) {
            if let offer = e.supplierOffers(companyID: id, good: row.good).first { return (row.good, offer) }
        }
        throw SetupFailure("no supplier offers")
    }

    private func sign(_ e: inout GameEngine, _ id: Int, _ pick: (good: GoodID, offer: SupplierOffer)) throws -> SupplierContractRow {
        guard case .signed(let row) = e.supplierChoose(companyID: id, good: pick.good, sellerID: pick.offer.sellerID) else { throw SetupFailure("not signed") }
        return row
    }

    func testChoosingASupplierStoresOneContractAtTheSellersListedPrice() throws {
        var (e, ids) = try game()
        let pick = try firstOffer(e, ids[0])
        let row = try sign(&e, ids[0], pick)
        XCTAssertEqual(row.unitPrice, pick.offer.listedPrice)
        XCTAssertEqual(row.weeksLeft, SupplierRules.termWeeks)
        XCTAssertEqual(row.sellerID, pick.offer.sellerID)
        let stored = try XCTUnwrap(SupplierBook.contract(e.state, companyID: ids[0], good: pick.good, key: pick.offer.sellerID))
        XCTAssertEqual(stored.endWeek, e.state.week + SupplierRules.termWeeks)
        XCTAssertEqual(e.supplierGoods(companyID: ids[0]).first { $0.good == pick.good }?.contracts.first?.id, row.id)
    }

    func testChoosingAnotherSupplierReplacesTheFirstOne() throws {
        var (e, ids) = try game()
        e.update { s, d, _ in PlayerMarketWeek.run(&s, data: d) }
        var chosen: (good: GoodID, offers: [SupplierOffer])?
        for row in e.supplierGoods(companyID: ids[0]) {
            let offers = e.supplierOffers(companyID: ids[0], good: row.good)
            if offers.count >= 2 { chosen = (row.good, offers); break }
        }
        let pick = try XCTUnwrap(chosen)
        _ = try sign(&e, ids[0], (pick.good, pick.offers[0]))
        _ = try sign(&e, ids[0], (pick.good, pick.offers[1]))
        let list = SupplierBook.contracts(e.state, companyID: ids[0], good: pick.good)
        XCTAssertEqual(list.count, 1)
        XCTAssertEqual(list.first?.sellerID, pick.offers[1].sellerID)
    }

    func testTheOfferListShowsTheSellersOwnPriceAndHowMuchOfTheNeedItCovers() throws {
        let (e, ids) = try game()
        let pick = try firstOffer(e, ids[0])
        XCTAssertGreaterThan(pick.offer.listedPrice, 0)
        XCTAssertGreaterThan(pick.offer.weeklyOrder, 0)
        XCTAssertEqual(pick.offer.coverage, min(1, Double(pick.offer.freeCapacity) / Double(pick.offer.weeklyOrder)), accuracy: 1e-9)
        XCTAssertEqual(pick.offer.isFull, pick.offer.freeCapacity < 1)
        let all = e.supplierOffers(companyID: ids[0], good: pick.good)
        let seller = all.filter { $0.sellerID != MarketFiller.owner.computerID }.map(\.listedPrice)
        XCTAssertEqual(seller, seller.sorted())
    }

    func testASellerWithNoFreeCapacityRefusesTheOrder() throws {
        var (e, ids) = try game()
        e.update { s, d, _ in PlayerMarketWeek.run(&s, data: d) }
        var chosen: (good: GoodID, offer: SupplierOffer)?
        for row in e.supplierGoods(companyID: ids[0]) {
            if let offer = e.supplierOffers(companyID: ids[0], good: row.good).first(where: { $0.sellerID != MarketFiller.owner.computerID }) { chosen = (row.good, offer); break }
        }
        let pick = try XCTUnwrap(chosen)
        e.update { s, _, _ in
            let c = SupplierContract(id: s.makeID(), companyID: -1, good: pick.good, source: .seller(pick.offer.sellerID), sellerName: "x", unitPrice: 1,
                                     unitsPerWeek: pick.offer.capacity, startWeek: s.week, endWeek: s.week + 13)
            _ = SupplierBook.put(&s, c)
        }
        let after = try XCTUnwrap(e.supplierOffers(companyID: ids[0], good: pick.good).first { $0.sellerID == pick.offer.sellerID })
        XCTAssertTrue(after.isFull)
        XCTAssertEqual(after.coverage, 0)
        XCTAssertEqual(after.promised, pick.offer.capacity)
        guard case .refused = e.supplierChoose(companyID: ids[0], good: pick.good, sellerID: pick.offer.sellerID) else { return XCTFail("a full seller took an order") }
        XCTAssertNil(SupplierBook.contract(e.state, companyID: ids[0], good: pick.good, key: pick.offer.sellerID))
    }

    func testAPartlyFreeSellerTakesOnlyWhatItCanCoverAndSaysSo() throws {
        var (e, ids) = try game()
        e.update { s, d, _ in PlayerMarketWeek.run(&s, data: d) }
        var chosen: (good: GoodID, offer: SupplierOffer)?
        for row in e.supplierGoods(companyID: ids[0]) {
            if let offer = e.supplierOffers(companyID: ids[0], good: row.good).first(where: { $0.sellerID != MarketFiller.owner.computerID && $0.capacity > 2 }) { chosen = (row.good, offer); break }
        }
        let pick = try XCTUnwrap(chosen)
        e.update { s, _, _ in
            let c = SupplierContract(id: s.makeID(), companyID: -1, good: pick.good, source: .seller(pick.offer.sellerID), sellerName: "x", unitPrice: 1,
                                     unitsPerWeek: pick.offer.capacity - 1, startWeek: s.week, endWeek: s.week + 13)
            _ = SupplierBook.put(&s, c)
        }
        let offer = try XCTUnwrap(e.supplierOffers(companyID: ids[0], good: pick.good).first { $0.sellerID == pick.offer.sellerID })
        XCTAssertEqual(offer.freeCapacity, 1)
        XCTAssertLessThan(offer.coverage, 1)
        let row = try sign(&e, ids[0], (pick.good, offer))
        XCTAssertEqual(row.unitsPerWeek, 1)
        XCTAssertEqual(row.coverage, offer.coverage, accuracy: 1e-9)
    }

    func testOwnProductionPostsANoteWithTheOrderAndTheCapacityUsed() throws {
        var (e, ids) = try game()
        emptyStock(&e)
        let good = try XCTUnwrap(e.supplierGoods(companyID: ids[0]).first).good
        addProductionStock(&e, good: good, quantity: 40, unitCost: 0.4)
        XCTAssertEqual(e.supplierSetOwn(companyID: ids[0], good: good), .done)
        let note = try XCTUnwrap(e.state.inbox.first { $0.title.contains("is a new business customer for") })
        XCTAssertTrue(note.body.contains("a week"))
        XCTAssertTrue(note.body.contains("expand") || note.body.contains("percent"))
    }

    func testNothingRestocksWithoutAContractOnceSuppliersAreOpen() throws {
        var (e, ids) = try game()
        emptyStock(&e)
        let good = try XCTUnwrap(e.supplierGoods(companyID: ids[0]).first).good
        for _ in 0..<42 { e.nextDay() }
        XCTAssertEqual(e.state.marketStockQuantity(of: e.state.playerOwner, good: good, countryCode: "UK"), 0)
        XCTAssertTrue(e.supplierGoods(companyID: ids[0]).allSatisfy { $0.onHand == 0 && $0.inTransit == 0 })
    }

    func testAStandingOrderBringsGoodsForThatBusinessAtTheSellersPrice() throws {
        var (e, ids) = try game()
        emptyStock(&e)
        XCTAssertGreaterThan(e.supplierPickCheapest(companyID: ids[0]), 0)
        let contracts = SupplierBook.contracts(e.state, companyID: ids[0])
        var expected: [GoodID: Double] = [:]
        for c in contracts {
            let row = try XCTUnwrap(e.supplierGoods(companyID: ids[0]).first { $0.good == c.good }?.contracts.first)
            expected[c.good] = row.priceAfterGroup
        }
        e.update { s, d, _ in SupplierRestock.run(&s, companyIndex: s.companyIndex(ids[0])!, data: d) }
        for c in contracts {
            let after = try XCTUnwrap(SupplierBook.contract(e.state, companyID: ids[0], good: c.good, key: c.key))
            guard after.delivered > 0 else { continue }
            XCTAssertEqual(after.spent / Double(after.delivered), try XCTUnwrap(expected[c.good]), accuracy: 0.011, c.good.rawValue)
        }
        for _ in 0..<14 { e.nextDay() }
        let supplied = contracts.reduce(0.0) { $0 + e.state.suppliedStockQuantity(good: $1.good, countryCode: "UK", forBusiness: ids[0]) }
        XCTAssertGreaterThan(supplied, 0)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
    }

    func testASupplierOrderSettlesLikeABuyFromTheMarket() throws {
        let (base, ids) = try game()
        let pick = try firstOffer(base, ids[0])
        let listing = try XCTUnwrap(base.state.supplierListing(sellerID: pick.offer.sellerID, good: pick.good, countryCode: "UK", world: base.state.marketWorld))
        var viaMarket = base
        var viaSupplier = base
        XCTAssertFalse(viaMarket.buyFromMarket(listingID: listing.id, quantity: 100).isRefused)
        XCTAssertEqual(viaSupplier.supplierOrderOnce(companyID: ids[0], good: pick.good, sellerID: pick.offer.sellerID, quantity: 100), .done)
        XCTAssertEqual(viaSupplier.state.cash, viaMarket.state.cash, accuracy: 0.001)
        XCTAssertEqual(viaSupplier.state.statement.first?.label, viaMarket.state.statement.first?.label)
        XCTAssertEqual(viaSupplier.state.statement.first?.amount, viaMarket.state.statement.first?.amount)
        XCTAssertTrue(Ledger.gaps(viaSupplier.state).isEmpty)
    }

    func testSeveralBusinessesBuyingTheSameGoodGetTheGroupDiscount() throws {
        var (e, ids) = try game(trades: ["cafe", "bakery"])
        let shared = try XCTUnwrap(e.supplierGoods(companyID: ids[0]).map(\.good).first { g in e.supplierGoods(companyID: ids[1]).contains { $0.good == g } })
        let offer = try XCTUnwrap(e.supplierOffers(companyID: ids[0], good: shared).first)
        XCTAssertEqual(SupplierBook.groupRate(e.state, companyID: ids[0], good: shared), 0)
        let one = try sign(&e, ids[0], (shared, offer))
        XCTAssertEqual(one.groupRate, 0)
        let two = try sign(&e, ids[1], (shared, offer))
        XCTAssertEqual(two.groupRate, GroupPurchasing.rate(members: 2, cap: GroupPurchasing.hardCap), accuracy: 1e-9)
        XCTAssertLessThan(two.priceAfterGroup, two.unitPrice)
        let first = try XCTUnwrap(e.supplierGoods(companyID: ids[0]).first { $0.good == shared }?.contracts.first)
        XCTAssertEqual(first.groupRate, two.groupRate, accuracy: 1e-9)
    }

    func testTheGroupRateGrowsWithMembersAndStopsAtTheCap() {
        XCTAssertEqual(SupplierRules.groupRate(members: 1), 0)
        XCTAssertEqual(SupplierRules.groupRate(members: 5), GroupPurchasing.rate(members: 5, cap: GroupPurchasing.hardCap), accuracy: 1e-9)
        XCTAssertEqual(SupplierRules.groupRate(members: 5000), GroupPurchasing.hardCap)
    }

    func testGroupPriceIsWhatIsPaid() throws {
        var (e, ids) = try game(trades: ["cafe", "bakery"])
        let shared = try XCTUnwrap(e.supplierGoods(companyID: ids[0]).map(\.good).first { g in e.supplierGoods(companyID: ids[1]).contains { $0.good == g } })
        let offer = try XCTUnwrap(e.supplierOffers(companyID: ids[0], good: shared).first)
        _ = try sign(&e, ids[0], (shared, offer))
        let second = try sign(&e, ids[1], (shared, offer))
        emptyStock(&e)
        e.update { s, d, _ in SupplierRestock.run(&s, companyIndex: s.companyIndex(ids[1])!, data: d) }
        let after = try XCTUnwrap(SupplierBook.contract(e.state, companyID: ids[1], good: shared, key: offer.sellerID))
        XCTAssertGreaterThan(after.delivered, 0)
        XCTAssertEqual(after.spent / Double(after.delivered), second.priceAfterGroup, accuracy: 0.011)
    }

    private func addProductionStock(_ e: inout GameEngine, good: GoodID, quantity: Double, unitCost: Double) {
        e.update { s, _, _ in
            let detail: [String: JSONValue] = [StockDetail.good: .string(good.rawValue), StockDetail.quantity: .number(quantity), StockDetail.unitCost: .number(unitCost),
                                               StockDetail.week: .number(Double(s.week)), StockDetail.warehouse: .number(Double(GameState.yardID)), StockDetail.value: .number(quantity * unitCost)]
            _ = s.addHolding(.stockLot, owner: s.playerOwner, detail: detail)
        }
    }

    func testYourOwnProductionSuppliesYourBusinessAtCostWithNoCash() throws {
        var (e, ids) = try game()
        emptyStock(&e)
        let good = try XCTUnwrap(e.supplierGoods(companyID: ids[0]).first).good
        XCTAssertTrue(e.supplierSetOwn(companyID: ids[0], good: good).isRefused)
        addProductionStock(&e, good: good, quantity: 50_000, unitCost: 0.4)
        XCTAssertEqual(e.supplierSetOwn(companyID: ids[0], good: good), .done)
        let cash = e.state.cash
        let statementLines = e.state.statement.count
        let produced = e.state.stockHeld(of: good)
        e.update { s, d, _ in SupplierRestock.run(&s, companyIndex: s.companyIndex(ids[0])!, data: d) }
        let moved = e.state.suppliedStockQuantity(good: good, countryCode: "UK", forBusiness: ids[0])
        XCTAssertGreaterThan(moved, 0)
        XCTAssertEqual(e.state.cash, cash)
        XCTAssertEqual(e.state.statement.count, statementLines)
        XCTAssertEqual(e.state.stockHeld(of: good), produced - moved, accuracy: 0.001)
        let lot = try XCTUnwrap(e.state.marketLots(of: e.state.playerOwner, good: good, countryCode: "UK", forBusiness: ids[0]).first { $0.detail[MarketStockDetail.business]?.int == ids[0] })
        XCTAssertEqual(lot.detail[MarketStockDetail.unitCost]?.double ?? 0, 0.4, accuracy: 1e-9)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
    }

    func testAContractRenewsOnTheSameTermsWhenItsLengthHasRun() throws {
        var (e, ids) = try game()
        let pick = try firstOffer(e, ids[0])
        _ = try sign(&e, ids[0], pick)
        e.update { s, d, _ in
            s.week += 14
            SupplierRestock.run(&s, companyIndex: s.companyIndex(ids[0])!, data: d)
        }
        let renewed = try XCTUnwrap(SupplierBook.contract(e.state, companyID: ids[0], good: pick.good, key: pick.offer.sellerID))
        XCTAssertEqual(renewed.endWeek - renewed.startWeek, 13)
        XCTAssertGreaterThan(renewed.endWeek, e.state.week)
        XCTAssertTrue(e.state.inbox.contains { $0.title == "A supply contract was renewed" })
    }

    func testASupplierWhoCannotDeliverLosesTheContractAfterThreeQuietWeeks() throws {
        var (e, ids) = try game()
        e.update { s, d, _ in PlayerMarketWeek.run(&s, data: d) }
        emptyStock(&e)
        var chosen: (good: GoodID, offer: SupplierOffer)?
        for row in e.supplierGoods(companyID: ids[0]) {
            if let offer = e.supplierOffers(companyID: ids[0], good: row.good).first(where: { $0.sellerID != MarketFiller.owner.computerID }) { chosen = (row.good, offer); break }
        }
        let pick = try XCTUnwrap(chosen)
        _ = try sign(&e, ids[0], pick)
        e.update { s, d, _ in
            var world = s.marketWorld
            world.market.listings.removeAll { $0.seller.computerID == pick.offer.sellerID && $0.good == pick.good }
            s.marketWorld = world
            for r in s.holdings.held(by: .player(pick.offer.sellerID), kind: .stockLot) where r.detail[MarketStockDetail.good]?.string == pick.good.rawValue { _ = try? s.holdings.remove(r.ref) }
            for _ in 0..<4 {
                SupplierRestock.run(&s, companyIndex: s.companyIndex(ids[0])!, data: d)
                s.week += 1
            }
        }
        XCTAssertNil(SupplierBook.contract(e.state, companyID: ids[0], good: pick.good, key: pick.offer.sellerID))
        XCTAssertTrue(e.state.inbox.contains { $0.title == "Your supplier stopped delivering" })
    }

    func testAContractedSellerDeliversFromItsStockEvenWithoutAPublicListing() throws {
        var (e, ids) = try game()
        e.update { s, d, _ in PlayerMarketWeek.run(&s, data: d) }
        emptyStock(&e)
        var chosen: (good: GoodID, offer: SupplierOffer)?
        for row in e.supplierGoods(companyID: ids[0]) {
            if let offer = e.supplierOffers(companyID: ids[0], good: row.good).first(where: { $0.sellerID != MarketFiller.owner.computerID }) { chosen = (row.good, offer); break }
        }
        let pick = try XCTUnwrap(chosen)
        _ = try sign(&e, ids[0], pick)
        e.update { s, d, _ in
            var world = s.marketWorld
            world.market.listings.removeAll { $0.seller.computerID == pick.offer.sellerID && $0.good == pick.good }
            s.marketWorld = world
            SupplierRestock.run(&s, companyIndex: s.companyIndex(ids[0])!, data: d)
        }
        XCTAssertGreaterThan(SupplierBook.contract(e.state, companyID: ids[0], good: pick.good, key: pick.offer.sellerID)?.delivered ?? 0, 0)
    }

    func testBeforeSuppliersOpenTheBusinessStillBuysOnTheOpenMarket() throws {
        var (e, ids) = try game()
        e.update { s, _, _ in s.rest["ldr"] = .object([:]) }
        XCTAssertFalse(e.suppliersOpen)
        let pick = try firstOffer(e, ids[0])
        XCTAssertEqual(e.supplierChoose(companyID: ids[0], good: pick.good, sellerID: pick.offer.sellerID), .refused(FeatureUnlocks.lockLine(.suppliers)))
        emptyStock(&e)
        for _ in 0..<14 { e.nextDay() }
        let held = e.supplierGoods(companyID: ids[0]).reduce(0) { $0 + $1.onHand }
        XCTAssertGreaterThan(held, 0)
    }

    func testSuppliedStockBelongsToTheBusinessItWasBoughtFor() throws {
        var (e, ids) = try game(trades: ["cafe", "bakery"])
        emptyStock(&e)
        let shared = try XCTUnwrap(e.supplierGoods(companyID: ids[0]).map(\.good).first { g in e.supplierGoods(companyID: ids[1]).contains { $0.good == g } && !e.supplierOffers(companyID: ids[0], good: g).isEmpty && MarketCatalog(state: e.state, data: e.data).production.good(g)?.kind != .service })
        let offer = try XCTUnwrap(e.supplierOffers(companyID: ids[0], good: shared).first)
        _ = try sign(&e, ids[0], (shared, offer))
        e.update { s, d, _ in SupplierRestock.run(&s, companyIndex: s.companyIndex(ids[0])!, data: d) }
        for _ in 0..<8 { e.nextDay() }
        XCTAssertGreaterThan(e.supplierGoods(companyID: ids[0]).first { $0.good == shared }?.onHand ?? 0, 0)
        XCTAssertEqual(e.supplierGoods(companyID: ids[1]).first { $0.good == shared }?.onHand, 0)
    }

    func testTheOpeningStepIsDoneOnceEveryGoodHasASupplier() throws {
        var (e, ids) = try game()
        XCTAssertFalse(e.supplierStepDone(companyID: ids[0]))
        XCTAssertGreaterThan(e.supplierPickCheapest(companyID: ids[0]), 0)
        XCTAssertTrue(e.supplierStepDone(companyID: ids[0]))
        XCTAssertEqual(e.supplierPickCheapest(companyID: ids[0]), 0)
    }

    func testABusinessWithoutASupplierIsToldOnceInAWhile() throws {
        var (e, ids) = try game()
        emptyStock(&e)
        for _ in 0..<7 { e.nextDay() }
        let title = e.state.inbox.filter { $0.title.hasSuffix("has no supplier for") || $0.title.contains("has no supplier for") }
        XCTAssertEqual(title.count, 1)
        _ = ids
    }

    func testSuppliersSitAtLevelSixInTheUnlockTable() {
        XCTAssertEqual(FeatureUnlocks.unlockLevel(.suppliers), 6)
        XCTAssertEqual(Gate.suppliers.feature, .suppliers)
    }

    private func externalSupply(seller: String, buyer: String, good raw: String) throws {
        var (e, ids) = try game(trades: [seller, buyer])
        let good = GoodID(rawValue: raw)
        for _ in 0..<21 { e.nextDay() }
        emptyStock(&e)
        if ["power", "oilgas", "salmon"].contains(seller) { e.update { s, _, _ in s.companies[s.companyIndex(ids[0])!].lastWeek.raw["units"] = .number(50_000) } }
        let offers = e.supplierOffers(companyID: ids[1], good: good).filter { $0.sellerID == "co:\(ids[0])" }
        let offer = try XCTUnwrap(offers.first, "\(seller) offers no \(raw)")
        XCTAssertGreaterThan(offer.capacity, 0)
        XCTAssertGreaterThan(offer.listedPrice, 0)
        XCTAssertEqual(offer.sellerName, e.state.company(ids[0])?.name)
        let row = try sign(&e, ids[1], (good, offer))
        XCTAssertEqual(row.sellerID, offer.sellerID)
        let cash = e.state.cash
        let revenue = e.state.company(ids[0])?.activity.week["rev"] ?? 0
        e.update { s, d, _ in SupplierRestock.run(&s, companyIndex: s.companyIndex(ids[1])!, data: d) }
        let contract = try XCTUnwrap(SupplierBook.contract(e.state, companyID: ids[1], good: good, key: offer.sellerID))
        XCTAssertGreaterThan(contract.delivered, 0)
        XCTAssertGreaterThan(e.state.suppliedStockQuantity(good: good, countryCode: "UK", forBusiness: ids[1]), 0)
        XCTAssertEqual((e.state.company(ids[0])?.activity.week["rev"] ?? 0) - revenue, contract.spent, accuracy: 1.01)
        XCTAssertEqual(e.state.cash, cash, accuracy: 1.01)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
    }

    func testASalmonFarmSuppliesACafe() throws { try externalSupply(seller: "salmon", buyer: "cafe", good: "salmon") }
    func testAnOilCompanySuppliesFuelToATaxiFirm() throws { try externalSupply(seller: "oilgas", buyer: "taxi", good: "fuel") }
    func testAPowerCompanySuppliesABakery() throws { try externalSupply(seller: "power", buyer: "bakery", good: "power") }
    func testAnAccountingFirmSuppliesAccountingHoursToACafe() throws { try externalSupply(seller: "acctfirm", buyer: "cafe", good: "accounting") }
}
