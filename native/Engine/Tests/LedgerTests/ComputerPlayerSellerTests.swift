import XCTest
import GameCore
import PlayerMarket
import Production
@testable import ComputerPlayers

final class ComputerPlayerSellerTests: XCTestCase {
    typealias F = ComputerPlayerFixtures
    let goodsRoles: [ComputerPlayerRole] = [.goodsSeller]

    func listedGoods(_ actions: [PlannedAction]) -> [(GoodID, Int, Double, ComputerPlayerReason)] {
        actions.compactMap { planned in
            if case .listGoods(let good, let quantity, let price) = planned.action { return (good, quantity, price, planned.reason) }
            return nil
        }
    }

    func testEssentialGoodHeldIsListedNearReference() {
        let holdings = ComputerPlayerHoldings(cash: 1000, stockLots: [StockLot(good: F.bread, quantity: 20, unitCost: 7)])
        let listed = listedGoods(F.plan(F.profile(roles: goodsRoles), holdings, F.market()))
        let bread = listed.first { $0.0 == F.bread }
        XCTAssertNotNil(bread)
        XCTAssertEqual(bread?.2 ?? 0, 10, accuracy: 10 * 0.06)
        XCTAssertEqual(bread?.3, .essentialGoodMissingInCountry)
    }

    func testAlreadyOfferedEssentialIsNotListedAgain() {
        let own = F.listing(id: 1, seller: "cp-NO-1", good: F.bread, quantity: 20, price: 10)
        let holdings = ComputerPlayerHoldings(cash: 0, stockLots: [StockLot(good: F.bread, quantity: 5, unitCost: 7)])
        let actions = F.plan(F.profile(roles: goodsRoles, boldness: 0.5), holdings, F.market(listings: [own]))
        XCTAssertTrue(listedGoods(actions).filter { $0.0 == F.bread && $0.3 != .surplusUndercut }.isEmpty)
    }

    func testListingOutsideBandIsWithdrawnAndRelistedInsideBand() {
        let stale = F.listing(id: 4, seller: "cp-NO-1", good: F.bread, quantity: 10, price: 25)
        let actions = F.plan(F.profile(roles: goodsRoles), ComputerPlayerHoldings(cash: 0), F.market(listings: [stale]))
        XCTAssertEqual(actions.first?.action, .withdrawListing(listingID: 4))
        XCTAssertEqual(actions.first?.reason, .offerOutsideBand)
        let relisted = listedGoods(actions).first { $0.0 == F.bread }
        XCTAssertEqual(relisted?.1, 10)
        XCTAssertTrue(PriceBand.contains(relisted?.2 ?? 0, reference: 10))
    }

    func testOverpricedOldListingIsRepriced() {
        let old = F.listing(id: 5, seller: "cp-NO-1", good: F.bread, quantity: 10, price: 15, listedOn: F.today - 20)
        let actions = F.plan(F.profile(roles: goodsRoles), ComputerPlayerHoldings(cash: 0), F.market(listings: [old]))
        XCTAssertEqual(actions.first?.reason, .offerStale)
        XCTAssertLessThan(listedGoods(actions).first { $0.0 == F.bread }?.2 ?? 99, 11)
    }

    func testOverpricedFreshListingIsKept() {
        let fresh = F.listing(id: 5, seller: "cp-NO-1", good: F.bread, quantity: 10, price: 15, listedOn: F.today - 2)
        let actions = F.plan(F.profile(roles: goodsRoles), ComputerPlayerHoldings(cash: 0), F.market(listings: [fresh]))
        XCTAssertFalse(actions.contains { $0.action == .withdrawListing(listingID: 5) })
    }

    func testListingNearExpiryIsRenewed() {
        let ending = F.listing(id: 6, seller: "cp-NO-1", good: F.bread, quantity: 40, price: 10, expires: F.today + 3)
        let actions = F.plan(F.profile(roles: goodsRoles), ComputerPlayerHoldings(cash: 0), F.market(listings: [ending]))
        XCTAssertTrue(actions.contains { $0.action == .renewListing(listingID: 6) && $0.reason == .offerNearingExpiry })
    }

    func testSurplusIsListedBelowRivalAndInsideBand() {
        let rival = F.listing(id: 9, seller: "rival", good: F.milk, price: 3)
        let holdings = ComputerPlayerHoldings(cash: 0, stockLots: [StockLot(good: F.milk, quantity: 500, unitCost: 2)])
        let actions = F.plan(F.profile(roles: goodsRoles, boldness: 1), holdings, F.market(listings: [rival]))
        let surplus = listedGoods(actions).first { $0.3 == .surplusUndercut }
        XCTAssertNotNil(surplus)
        XCTAssertLessThan(surplus?.2 ?? 99, 3)
        XCTAssertTrue(PriceBand.contains(surplus?.2 ?? 0, reference: 3))
    }

    func testRestockBuysCheapestBelowReferenceOnly() {
        let dear = F.listing(id: 1, seller: "rival", good: F.bread, price: 10.5)
        let cheap = F.listing(id: 2, seller: "rival", good: F.bread, price: 8)
        let own = F.listing(id: 3, seller: "cp-NO-1", good: F.bread, quantity: 1, price: 6)
        let actions = F.plan(F.profile(roles: goodsRoles), ComputerPlayerHoldings(cash: 5000), F.market(listings: [dear, cheap, own]))
        let buys = actions.compactMap { planned -> Int? in
            if case .buyListing(let id, _) = planned.action, planned.reason == .restockBelowReference { return id }
            return nil
        }
        XCTAssertTrue(buys.contains(2))
        XCTAssertFalse(buys.contains(1))
        XCTAssertFalse(buys.contains(3))
    }

    func testRestockDoesNotBuyWhenIncomingCoversTarget() {
        let cheap = F.listing(id: 2, seller: "rival", good: F.bread, price: 8)
        let holdings = ComputerPlayerHoldings(cash: 5000, incoming: [F.bread: 500, F.flour: 500])
        let actions = F.plan(F.profile(roles: goodsRoles), holdings, F.market(listings: [cheap]))
        XCTAssertTrue(actions.isEmpty)
    }

    func testProducerStartsBatchWhenInputsHeld() {
        let recipe = ProducerRecipe(output: F.bread, outputPerBatch: 10, inputs: [RecipeInput(good: F.flour, quantity: 5)], machine: .oven, overheadCostPerBatch: 20)
        let holdings = ComputerPlayerHoldings(cash: 1000, stockLots: [StockLot(good: F.flour, quantity: 100, unitCost: 3)], incoming: [F.flour: 500])
        let actions = F.plan(F.profile(roles: [.producer]), holdings, F.market(), recipes: [recipe])
        let production = actions.first { if case .startProduction = $0.action { return true } else { return false } }
        XCTAssertEqual(production?.reason, .producedForStock)
        if case .startProduction(let output, let batches) = production?.action {
            XCTAssertEqual(output, F.bread)
            XCTAssertGreaterThan(batches, 0)
            XCTAssertLessThanOrEqual(batches * 5, 100)
        }
    }

    func testProducerBuysMissingInputsBelowReference() {
        let recipe = ProducerRecipe(output: F.bread, outputPerBatch: 10, inputs: [RecipeInput(good: F.flour, quantity: 5)], machine: .oven, overheadCostPerBatch: 20)
        let flourOffer = F.listing(id: 11, seller: "rival", good: F.flour, price: 3.2)
        let holdings = ComputerPlayerHoldings(cash: 2000, incoming: [F.flour: 0])
        let actions = F.plan(F.profile(roles: [.producer]), holdings, F.market(listings: [flourOffer]), recipes: [recipe])
        XCTAssertTrue(actions.contains { $0.reason == .restockInput })
    }

    func testBuyingNeverExceedsCash() {
        let cheap = F.listing(id: 2, seller: "rival", good: F.bread, quantity: 1000, price: 8)
        let holdings = ComputerPlayerHoldings(cash: 100)
        let actions = F.plan(F.profile(roles: goodsRoles), holdings, F.market(listings: [cheap]))
        let spent = actions.reduce(0.0) { total, planned in
            if case .buyListing(_, let quantity) = planned.action { return total + 8 * Double(quantity) }
            return total
        }
        XCTAssertLessThanOrEqual(spent, 100)
    }

    func testCautiousPricesAboveBoldPrices() {
        let holdings = ComputerPlayerHoldings(cash: 0, stockLots: [StockLot(good: F.bread, quantity: 5, unitCost: 7)])
        let cautious = listedGoods(F.plan(F.profile(roles: goodsRoles, boldness: 0), holdings, F.market())).first?.2 ?? 0
        let bold = listedGoods(F.plan(F.profile(roles: goodsRoles, boldness: 1), holdings, F.market())).first?.2 ?? 0
        XCTAssertGreaterThan(cautious, bold)
    }

    func testEquipmentDealerListsIdleEquipmentOnce() {
        let idle = AssetRef(kind: .equipment, id: 1)
        let busy = AssetRef(kind: .equipment, id: 2)
        let listed = AssetRef(kind: .vehicle, id: 3)
        let holdings = ComputerPlayerHoldings(cash: 0, equipment: [
            OwnedEquipment(asset: idle, value: 4800),
            OwnedEquipment(asset: busy, value: 4800, isIdle: false),
            OwnedEquipment(asset: listed, value: 4800),
        ])
        let market = F.market(listings: [F.equipmentListing(id: 20, seller: "cp-NO-1", asset: listed, price: 4800)])
        let actions = F.plan(F.profile(roles: [.equipmentDealer]), holdings, market)
        let listings = actions.compactMap { planned -> (AssetRef, Double)? in
            if case .listEquipment(let asset, let price) = planned.action { return (asset, price) }
            return nil
        }
        XCTAssertEqual(listings.map(\.0), [idle])
        XCTAssertTrue(PriceBand.contains(listings[0].1, reference: 5000))
    }
}
