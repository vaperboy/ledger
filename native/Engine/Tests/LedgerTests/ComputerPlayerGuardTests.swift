import XCTest
import GameCore
import Property
import Production
import PlayerMarket
@testable import ComputerPlayers

final class ComputerPlayerGuardTests: XCTestCase {
    typealias F = ComputerPlayerFixtures

    func violations(_ actions: [ComputerPlayerAction], holdings: ComputerPlayerHoldings, market: CountryMarketView = F.market(), recipes: [ProducerRecipe] = []) -> [DecisionViolationKind] {
        DecisionGuard.violations(of: actions.map { PlannedAction(action: $0, reason: .stockForSale) }, profile: F.profile(), holdings: holdings, market: market, recipes: recipes).map(\.kind)
    }

    let stocked = ComputerPlayerHoldings(cash: 100, stockLots: [StockLot(good: F.bread, quantity: 10, unitCost: 5)], equipment: [OwnedEquipment(asset: AssetRef(kind: .equipment, id: 1), value: 5000)])

    func testCleanActionsPass() {
        XCTAssertTrue(violations([.listGoods(good: F.bread, quantity: 10, unitPrice: 10)], holdings: stocked).isEmpty)
    }

    func testPriceOutsideBandIsFlagged() {
        XCTAssertEqual(violations([.listGoods(good: F.bread, quantity: 1, unitPrice: 21)], holdings: stocked), [.priceOutsideBand])
        XCTAssertEqual(violations([.listGoods(good: F.bread, quantity: 1, unitPrice: 4.9)], holdings: stocked), [.priceOutsideBand])
    }

    func testSellingMoreThanHeldIsFlaggedAcrossActions() {
        let kinds = violations([.listGoods(good: F.bread, quantity: 6, unitPrice: 10), .listGoods(good: F.bread, quantity: 6, unitPrice: 10)], holdings: stocked)
        XCTAssertEqual(kinds, [.sellsMoreThanHeld])
    }

    func testSellingAssetNotHeldOrTwiceIsFlagged() {
        let foreign = AssetRef(kind: .equipment, id: 99)
        XCTAssertEqual(violations([.listEquipment(asset: foreign, unitPrice: 5000)], holdings: stocked), [.sellsAssetNotHeld])
        let mine = AssetRef(kind: .equipment, id: 1)
        XCTAssertEqual(violations([.listEquipment(asset: mine, unitPrice: 5000), .listEquipment(asset: mine, unitPrice: 5000)], holdings: stocked), [.assetListedTwice])
    }

    func testBuyingOwnListingIsFlagged() {
        let own = F.listing(id: 1, seller: "cp-NO-1", good: F.bread, price: 10)
        XCTAssertTrue(violations([.buyListing(listingID: 1, quantity: 1)], holdings: stocked, market: F.market(listings: [own])).contains(.buysOwnListing))
    }

    func testBuyingBeyondCashOrListedIsFlagged() {
        let other = F.listing(id: 2, seller: "rival", good: F.bread, quantity: 5, price: 10)
        let kinds = violations([.buyListing(listingID: 2, quantity: 50)], holdings: stocked, market: F.market(listings: [other]))
        XCTAssertTrue(kinds.contains(.buysMoreThanListed))
        XCTAssertTrue(kinds.contains(.spendsMoreThanCash))
        XCTAssertEqual(violations([.buyListing(listingID: 77, quantity: 1)], holdings: stocked), [.buysUnknownListing])
    }

    func testEvictionWithoutRightsAndForeignListingAreFlagged() {
        let lease = F.lease(id: 1, landlord: "cp-NO-1", building: AssetRef(kind: .building, id: 1), missed: 1)
        let holdings = ComputerPlayerHoldings(cash: 0, leases: [lease])
        XCTAssertEqual(violations([.evictTenant(leaseID: 1)], holdings: holdings), [.evictsWithoutRights])
        let foreign = F.listing(id: 3, seller: "rival", good: F.bread, price: 10)
        XCTAssertEqual(violations([.withdrawListing(listingID: 3)], holdings: holdings, market: F.market(listings: [foreign])), [.touchesForeignListing])
    }

    func testProductionNeedsRecipeAndInputs() {
        let recipe = ProducerRecipe(output: F.bread, outputPerBatch: 10, inputs: [RecipeInput(good: F.flour, quantity: 5)], machine: .oven, overheadCostPerBatch: 1)
        XCTAssertEqual(violations([.startProduction(output: F.bread, batches: 1)], holdings: stocked), [.productionWithoutRecipe])
        XCTAssertEqual(violations([.startProduction(output: F.bread, batches: 1)], holdings: stocked, recipes: [recipe]), [.productionWithoutInputs])
    }

    func testPlannerOutputNeverBreaksTheRulesAcrossScenarios() {
        let recipe = ProducerRecipe(output: F.bread, outputPerBatch: 10, inputs: [RecipeInput(good: F.flour, quantity: 5)], machine: .oven, overheadCostPerBatch: 20)
        let building = AssetRef(kind: .building, id: 1)
        let listings = [
            F.listing(id: 1, seller: "rival", good: F.bread, price: 8),
            F.listing(id: 2, seller: "rival", good: F.flour, price: 3),
            F.listing(id: 3, seller: "cp-NO-1", good: F.milk, quantity: 30, price: 40, listedOn: F.today - 30),
            F.listing(id: 4, seller: "cp-NO-1", good: F.bread, quantity: 12, price: 10, expires: F.today + 2),
            F.rentListing(id: 5, seller: "rival", asset: AssetRef(kind: .building, id: 50), rent: 1200),
        ]
        for boldness in stride(from: 0.0, through: 1.0, by: 0.25) {
            for seed in 0..<10 {
                for cash in [0.0, 50, 400, 100000] {
                    let holdings = ComputerPlayerHoldings(
                        cash: cash,
                        stockLots: [StockLot(good: F.milk, quantity: 300, unitCost: 2), StockLot(good: F.flour, quantity: 40, unitCost: 3)],
                        equipment: [OwnedEquipment(asset: AssetRef(kind: .equipment, id: 1), value: 4000)],
                        buildings: [OwnedBuilding(asset: building, kind: .shop, estimatedMonthlyRent: 1500, occupancy: .empty)],
                        businesses: [RunningBusiness(id: 1, price: 30, marketPrice: 12, costFloor: 4)],
                        leases: [F.lease(id: 9, landlord: "cp-NO-1", building: AssetRef(kind: .building, id: 2), missed: 2)],
                        premisesWanted: true
                    )
                    let profile = F.profile(boldness: boldness)
                    let market = F.market(listings: listings)
                    let actions = ComputerPlayerPlanner.plan(profile: profile, holdings: holdings, market: market, recipes: [recipe], seed: seed)
                    XCTAssertEqual(DecisionGuard.violations(of: actions, profile: profile, holdings: holdings, market: market, recipes: [recipe]), [], "boldness \(boldness) seed \(seed) cash \(cash)")
                }
            }
        }
    }

    func testPlanIsDeterministicAndSeedChangesJitter() {
        let holdings = ComputerPlayerHoldings(cash: 1000, stockLots: [StockLot(good: F.bread, quantity: 20, unitCost: 7), StockLot(good: F.flour, quantity: 20, unitCost: 3)])
        let profile = F.profile(roles: [.goodsSeller])
        let first = F.plan(profile, holdings, F.market(), seed: 3)
        XCTAssertEqual(first, F.plan(profile, holdings, F.market(), seed: 3))
        XCTAssertNotEqual(first, F.plan(profile, holdings, F.market(), seed: 4))
    }

    func testEveryEssentialGoodGetsAnOfferWhenStockIsHeld() {
        let holdings = ComputerPlayerHoldings(cash: 0, stockLots: [StockLot(good: F.bread, quantity: 20, unitCost: 7), StockLot(good: F.flour, quantity: 20, unitCost: 3)])
        let actions = F.plan(F.profile(roles: [.goodsSeller]), holdings, F.market())
        let offered = Set(actions.compactMap { planned -> GoodID? in
            if case .listGoods(let good, _, _) = planned.action { return good }
            return nil
        })
        XCTAssertTrue(offered.isSuperset(of: [F.bread, F.flour]))
    }
}
