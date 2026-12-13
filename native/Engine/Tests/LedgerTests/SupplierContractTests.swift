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

    private func sign(_ e: inout GameEngine, _ id: Int, _ pick: (good: GoodID, offer: SupplierOffer), _ choice: SupplierRules.Choice = .init()) throws -> SupplierContractRow {
        let asking = SupplierRules.askingPrice(listed: pick.offer.listedPrice, choice)
        guard case .signed(let row) = e.supplierOffer(companyID: id, good: pick.good, sellerID: pick.offer.sellerID, choice: choice, price: asking) else { throw SetupFailure("not signed") }
        return row
    }

    func testSigningStoresAContractWithTheAgreedTerms() throws {
        var (e, ids) = try game()
        let pick = try firstOffer(e, ids[0])
        let choice = SupplierRules.Choice(leadID: "next", lengthWeeks: 26, generosity: .lean)
        let row = try sign(&e, ids[0], pick, choice)
        XCTAssertEqual(row.unitPrice, SupplierRules.askingPrice(listed: pick.offer.listedPrice, choice))
        XCTAssertEqual(row.leadDays, 1)
        XCTAssertEqual(row.weeksLeft, 26)
        XCTAssertEqual(row.generosity, .lean)
        XCTAssertEqual(row.sellerID, pick.offer.sellerID)
        let stored = try XCTUnwrap(SupplierBook.contract(e.state, companyID: ids[0], good: pick.good, key: pick.offer.sellerID))
        XCTAssertEqual(stored.unitPrice, row.unitPrice)
        XCTAssertEqual(stored.endWeek, e.state.week + 26)
        XCTAssertEqual(e.supplierGoods(companyID: ids[0]).first { $0.good == pick.good }?.contracts.first?.id, row.id)
    }

    func testLongerContractsAndFasterDeliveryMoveThePriceTheWayTheTableSays() {
        let listed = 10.0
        let base = SupplierRules.askingPrice(listed: listed, .init(leadID: "three", lengthWeeks: 13, generosity: .normal))
        XCTAssertLessThan(SupplierRules.askingPrice(listed: listed, .init(leadID: "three", lengthWeeks: 52, generosity: .normal)), base)
        XCTAssertGreaterThan(SupplierRules.askingPrice(listed: listed, .init(leadID: "next", lengthWeeks: 13, generosity: .normal)), base)
        XCTAssertGreaterThanOrEqual(SupplierRules.askingPrice(listed: listed, .init(leadID: "week", lengthWeeks: 52, generosity: .generous)), SupplierRules.floorPrice(listed: listed))
    }

    func testTheSellerCountersALowOfferAndAcceptsItsOwnCounter() throws {
        var (e, ids) = try game()
        let pick = try firstOffer(e, ids[0])
        let floor = SupplierRules.floorPrice(listed: pick.offer.listedPrice)
        let first = e.supplierOffer(companyID: ids[0], good: pick.good, sellerID: pick.offer.sellerID, choice: .init(), price: pick.offer.listedPrice * 0.82)
        guard case .counter(let price, _) = first else { return XCTFail("expected a counter, got \(first)") }
        XCTAssertGreaterThanOrEqual(price, floor)
        guard case .signed(let row) = e.supplierOffer(companyID: ids[0], good: pick.good, sellerID: pick.offer.sellerID, choice: .init(), price: price) else { return XCTFail("counter not accepted") }
        XCTAssertEqual(row.unitPrice, price)
    }

    func testAnInsultingOfferIsRefusedAndTheSellerEventuallyWalksAway() throws {
        var (e, ids) = try game()
        let pick = try firstOffer(e, ids[0])
        let low = pick.offer.listedPrice * 0.3
        XCTAssertEqual(e.supplierOffer(companyID: ids[0], good: pick.good, sellerID: pick.offer.sellerID, choice: .init(), price: low), .refused)
        var answer = SupplierReply.refused
        for _ in 0..<20 where answer == .refused { answer = e.supplierOffer(companyID: ids[0], good: pick.good, sellerID: pick.offer.sellerID, choice: .init(), price: low) }
        XCTAssertEqual(answer, .walkedAway)
        XCTAssertNil(SupplierBook.contract(e.state, companyID: ids[0], good: pick.good, key: pick.offer.sellerID))
        let view = try XCTUnwrap(e.supplierTalkView(companyID: ids[0], good: pick.good, sellerID: pick.offer.sellerID, choice: .init()))
        XCTAssertTrue(view.isClosed)
    }

    func testNothingRestocksWithoutAContractOnceSuppliersAreOpen() throws {
        var (e, ids) = try game()
        emptyStock(&e)
        let good = try XCTUnwrap(e.supplierGoods(companyID: ids[0]).first).good
        for _ in 0..<42 { e.nextDay() }
        XCTAssertEqual(e.state.marketStockQuantity(of: e.state.playerOwner, good: good, countryCode: "UK"), 0)
        XCTAssertTrue(e.supplierGoods(companyID: ids[0]).allSatisfy { $0.onHand == 0 && $0.inTransit == 0 })
    }

    func testAStandingOrderBringsGoodsForThatBusinessAtTheAgreedPrice() throws {
        var (e, ids) = try game()
        emptyStock(&e)
        XCTAssertGreaterThan(e.supplierPickCheapest(companyID: ids[0]), 0)
        let contracts = SupplierBook.contracts(e.state, companyID: ids[0])
        for _ in 0..<14 { e.nextDay() }
        for c in contracts {
            let after = try XCTUnwrap(SupplierBook.contract(e.state, companyID: ids[0], good: c.good, key: c.key))
            XCTAssertEqual(after.spent / Double(max(1, after.delivered)), c.unitPrice, accuracy: 0.011, c.good.rawValue)
        }
        let supplied = contracts.reduce(0.0) { $0 + e.state.suppliedStockQuantity(good: $1.good, countryCode: "UK", forBusiness: ids[0]) }
        XCTAssertGreaterThan(supplied, 0)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
    }

    func testTheDeliveryTimeInTheContractDelaysTheGoods() throws {
        var (e, ids) = try game()
        emptyStock(&e)
        let pick = try firstOffer(e, ids[0])
        _ = try sign(&e, ids[0], pick, .init(leadID: "week", lengthWeeks: 13, generosity: .normal))
        e.update { s, d, _ in SupplierRestock.run(&s, companyIndex: s.companyIndex(ids[0])!, data: d) }
        XCTAssertEqual(e.state.suppliedStockQuantity(good: pick.good, countryCode: "UK", forBusiness: ids[0]), 0)
        XCTAssertGreaterThan(e.supplierGoods(companyID: ids[0]).first { $0.good == pick.good }?.inTransit ?? 0, 0)
        for _ in 0..<8 { e.nextDay() }
        XCTAssertGreaterThan(e.state.suppliedStockQuantity(good: pick.good, countryCode: "UK", forBusiness: ids[0]), 0)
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

    func testAContractPriceBelowTheListingIsWhatTheBankStatementShows() throws {
        var (e, ids) = try game()
        emptyStock(&e)
        let pick = try firstOffer(e, ids[0])
        let choice = SupplierRules.Choice(leadID: "three", lengthWeeks: 52, generosity: .generous)
        let row = try sign(&e, ids[0], pick, choice)
        XCTAssertLessThan(row.unitPrice, pick.offer.listedPrice)
        let before = e.state.cash
        e.update { s, d, _ in SupplierRestock.run(&s, companyIndex: s.companyIndex(ids[0])!, data: d) }
        let paid = before - e.state.cash
        let units = SupplierBook.contract(e.state, companyID: ids[0], good: pick.good, key: pick.offer.sellerID)?.delivered ?? 0
        XCTAssertGreaterThan(units, 0)
        let line = try XCTUnwrap(e.state.statement.first { $0.amount < 0 && abs(abs($0.amount) - row.unitPrice * Double(units) * (1 - row.groupRate)) < Double(units) * 0.011 })
        XCTAssertLessThan(line.amount, 0)
        XCTAssertGreaterThan(paid, 0)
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
        XCTAssertTrue(e.supplierSetOwn(companyID: ids[0], good: good, choice: .init()).isRefused)
        addProductionStock(&e, good: good, quantity: 50_000, unitCost: 0.4)
        XCTAssertEqual(e.supplierSetOwn(companyID: ids[0], good: good, choice: .init()), .done)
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

    func testEndingASupplierCostsTwoWeeksOfTheOrder() throws {
        var (e, ids) = try game()
        let pick = try firstOffer(e, ids[0])
        let row = try sign(&e, ids[0], pick)
        let fee = e.supplierEndFee(companyID: ids[0], good: pick.good, sellerID: pick.offer.sellerID)
        XCTAssertEqual(fee, SupplierRules.cancelFee(unitPrice: row.unitPrice, unitsPerWeek: row.unitsPerWeek))
        XCTAssertEqual(fee, row.unitPrice * Double(row.unitsPerWeek) * 2, accuracy: 0.011)
        let cash = e.state.cash
        XCTAssertEqual(e.supplierEnd(companyID: ids[0], good: pick.good, sellerID: pick.offer.sellerID), .done)
        XCTAssertEqual(cash - e.state.cash, fee, accuracy: 0.001)
        XCTAssertEqual(e.state.statement.first?.label, "Fee to \(row.sellerName) for ending the supply")
        XCTAssertNil(SupplierBook.contract(e.state, companyID: ids[0], good: pick.good, key: pick.offer.sellerID))
    }

    func testAContractRenewsOnTheSameTermsWhenItsLengthHasRun() throws {
        var (e, ids) = try game()
        let pick = try firstOffer(e, ids[0])
        _ = try sign(&e, ids[0], pick, .init(leadID: "three", lengthWeeks: 13, generosity: .normal))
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
        _ = try sign(&e, ids[0], pick, .init(leadID: "next", lengthWeeks: 13, generosity: .normal))
        e.update { s, d, _ in
            var world = s.marketWorld
            world.market.listings.removeAll { $0.seller.computerID == pick.offer.sellerID && $0.good == pick.good }
            s.marketWorld = world
            SupplierRestock.run(&s, companyIndex: s.companyIndex(ids[0])!, data: d)
        }
        XCTAssertGreaterThan(SupplierBook.contract(e.state, companyID: ids[0], good: pick.good, key: pick.offer.sellerID)?.delivered ?? 0, 0)
    }

    func testASecondSupplierCoversWhatTheFirstCannotDeliver() throws {
        var (e, ids) = try game()
        e.update { s, d, _ in PlayerMarketWeek.run(&s, data: d) }
        emptyStock(&e)
        var chosen: (good: GoodID, sellers: [SupplierOffer])?
        for row in e.supplierGoods(companyID: ids[0]) {
            let offers = e.supplierOffers(companyID: ids[0], good: row.good).filter { $0.sellerID != MarketFiller.owner.computerID }
            if offers.count >= 2 { chosen = (row.good, offers); break }
        }
        let pick = try XCTUnwrap(chosen)
        for offer in pick.sellers.prefix(2) { _ = try sign(&e, ids[0], (pick.good, offer)) }
        XCTAssertEqual(SupplierBook.contracts(e.state, companyID: ids[0], good: pick.good).count, 2)
        e.update { s, d, _ in
            var world = s.marketWorld
            world.market.listings.removeAll { $0.seller.computerID == pick.sellers[0].sellerID && $0.good == pick.good }
            s.marketWorld = world
            for r in s.holdings.held(by: .player(pick.sellers[0].sellerID), kind: .stockLot) where r.detail[MarketStockDetail.good]?.string == pick.good.rawValue { _ = try? s.holdings.remove(r.ref) }
            SupplierRestock.run(&s, companyIndex: s.companyIndex(ids[0])!, data: d)
        }
        let second = SupplierBook.contract(e.state, companyID: ids[0], good: pick.good, key: pick.sellers[1].sellerID)
        XCTAssertGreaterThan(second?.delivered ?? 0, 0)
    }

    func testOnlyThreeSuppliersFitOnOneGood() throws {
        var (e, ids) = try game()
        let pick = try firstOffer(e, ids[0])
        for n in 1...4 {
            let key = "cp-test-\(n)"
            e.update { s, d, _ in
                let co = s.company(ids[0])!
                let c = SupplierContract(id: s.makeID(), companyID: co.id, good: pick.good, source: .seller(key), sellerName: key, unitPrice: 1, leadDays: 3, unitsPerWeek: 1,
                                         generosity: .normal, startWeek: s.week, endWeek: s.week + 13)
                let stored = SupplierBook.put(&s, c)
                XCTAssertEqual(stored, n <= SupplierBook.maxSuppliersPerGood)
            }
        }
        XCTAssertEqual(SupplierBook.contracts(e.state, companyID: ids[0], good: pick.good).count, 3)
    }

    func testBeforeSuppliersOpenTheBusinessStillBuysOnTheOpenMarket() throws {
        var (e, ids) = try game()
        e.update { s, _, _ in s.rest["ldr"] = .object([:]) }
        XCTAssertFalse(e.suppliersOpen)
        let pick = try firstOffer(e, ids[0])
        XCTAssertEqual(e.supplierOffer(companyID: ids[0], good: pick.good, sellerID: pick.offer.sellerID, choice: .init(), price: pick.offer.listedPrice), .blocked(FeatureUnlocks.lockLine(.suppliers)))
        emptyStock(&e)
        for _ in 0..<14 { e.nextDay() }
        let held = e.supplierGoods(companyID: ids[0]).reduce(0) { $0 + $1.onHand }
        XCTAssertGreaterThan(held, 0)
    }

    func testSuppliedStockBelongsToTheBusinessItWasBoughtFor() throws {
        var (e, ids) = try game(trades: ["cafe", "bakery"])
        emptyStock(&e)
        let shared = try XCTUnwrap(e.supplierGoods(companyID: ids[0]).map(\.good).first { g in e.supplierGoods(companyID: ids[1]).contains { $0.good == g } })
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

    func testSellingGoodsFromABuildingMovesTheStockOntoTheMarket() throws {
        var (e, ids) = try game()
        _ = ids
        let good = GoodID(rawValue: "milk")
        addProductionStock(&e, good: good, quantity: 500, unitCost: 0.3)
        let yard = AssetRef(kind: .building, id: GameState.yardID)
        let reference = try XCTUnwrap(e.marketReference(good: good, countryCode: "UK")).referencePrice
        let refused = e.sellGoodsAsSupplier(good: good, quantity: 100, unitPrice: reference * 10, from: yard)
        XCTAssertTrue(refused.isRefused)
        XCTAssertEqual(e.state.stockHeld(of: good), 500, accuracy: 1e-9)
        let done = e.sellGoodsAsSupplier(good: good, quantity: 100, unitPrice: reference, from: yard)
        XCTAssertFalse(done.isRefused)
        XCTAssertEqual(e.state.stockHeld(of: good), 400, accuracy: 1e-9)
        XCTAssertTrue(e.state.marketWorld.market.listings.contains { $0.seller == e.state.playerOwner && $0.good == good && $0.quantity == 100 })
    }
}
