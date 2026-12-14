import XCTest
import GameCore
import Countries
import Finance
@testable import Businesses
@testable import Events
@testable import Simulation

final class MoneyLoopClaimsTests: XCTestCase {
    func testMoneyPackClaimTwiceWithTheSameClaimPaysOnce() throws {
        var e = try MoneyLoop.rich()
        for pack in MoneyPacks.packs + [MoneyPacks.free] {
            let a = e.state.cash
            let first = e.claimMoneyPack(pack.id, claimID: "claim-\(pack.id)")
            let second = e.claimMoneyPack(pack.id, claimID: "claim-\(pack.id)")
            XCTAssertNotNil(first)
            XCTAssertNil(second, "pack \(pack.id): the same claim paid again \(String(describing: second))")
            XCTAssertEqual(e.state.cash - a, first ?? 0, accuracy: 0.01)
        }
    }

    func testMoneyPackClaimWithEmptyOrUnknownIDPaysNothing() throws {
        var e = try MoneyLoop.rich()
        let a = e.state.cash
        XCTAssertNil(e.claimMoneyPack(MoneyPacks.free.id, claimID: ""))
        XCTAssertNil(e.claimMoneyPack("nope", claimID: "x"))
        XCTAssertEqual(e.state.cash, a, accuracy: 0.01)
    }

    func testMoneyPackClaimAfterTheMemoryOverflowsDoesNotPayAnOldClaimAgain() throws {
        var e = try MoneyLoop.rich()
        _ = e.claimMoneyPack(MoneyPacks.free.id, claimID: "old")
        for i in 0..<(MoneyPacks.rememberLimit + 5) { _ = e.claimMoneyPack(MoneyPacks.free.id, claimID: "fill-\(i)") }
        let a = e.state.cash
        XCTAssertNil(e.claimMoneyPack(MoneyPacks.free.id, claimID: "old"), "claim 'old' paid again after \(MoneyPacks.rememberLimit + 5) newer claims: \(MoneyLoop.money(e.state.cash - a))")
    }

    func testBoxMoneyClaimTwiceWithTheSameClaimPaysOnce() throws {
        var e = try MoneyLoop.rich()
        let a = e.state.cash
        XCTAssertNotNil(e.claimBoxMoney(1000, claimID: "b1"))
        let mid = e.state.cash
        XCTAssertNil(e.claimBoxMoney(1000, claimID: "b1"))
        XCTAssertEqual(e.state.cash, mid, accuracy: 0.01)
        XCTAssertGreaterThan(mid, a)
    }

    func testBoxMoneyClaimAboveTheCapOrNegativeIsRefused() throws {
        var e = try MoneyLoop.rich()
        let a = e.state.cash
        XCTAssertNil(e.claimBoxMoney(BoxOdds.moneyCap + 1, claimID: "big"))
        XCTAssertNil(e.claimBoxMoney(-1000, claimID: "neg"))
        XCTAssertNil(e.claimBoxMoney(Int.max, claimID: "max"))
        XCTAssertEqual(e.state.cash, a, accuracy: 0.01)
    }

    func testAuctionCashSettlementTwiceWithTheSameClaimPaysOnce() throws {
        var e = try MoneyLoop.rich()
        _ = e.settleAuctionCash(500, claimID: "a1", label: "Sold at auction")
        let a = e.state.cash
        XCTAssertNil(e.settleAuctionCash(500, claimID: "a1", label: "Sold at auction"))
        XCTAssertEqual(e.state.cash, a, accuracy: 0.01)
    }

    func testAuctionCashSettlementAboveTheLargestLegitimateSaleIsRefused() throws {
        var e = try MoneyLoop.rich()
        let a = e.state.cash
        let cap = AuctionCash.maxProceeds(currency: e.homeCurrency)
        XCTAssertNil(e.settleAuctionCash(cap + 1, claimID: "huge", label: "Sold at auction"))
        XCTAssertNil(e.settleAuctionCash(Int.max, claimID: "max", label: "Sold at auction"))
        XCTAssertEqual(e.state.cash, a, accuracy: 0.01)
    }

    func testArtifactQuickSaleNeverPaysMoreThanItCostsToBuy() throws {
        for rarity in BoxRarity.allCases {
            for level in [0.01, 0.5, 1.0, 5.0, 200.0] {
                let quick = AuctionRules.quickSalePrice(rarity, priceLevel: level)
                let buy = AuctionMarket.suggestedStart(rarity, priceLevel: level)
                XCTAssertLessThanOrEqual(quick, buy, "\(rarity) at price level \(level): quick sale pays \(quick), the same item starts at \(buy)")
            }
        }
    }

    func testDayDropsClaimedTwiceGivesNothingTheSecondTime() throws {
        var e = try MoneyLoop.rich()
        for _ in 0..<14 { e.nextDay() }
        _ = e.claimDayDrops()
        let again = e.claimDayDrops()
        XCTAssertTrue(again.boxes.isEmpty && again.gold == 0, "second claim gave \(again.boxes.count) boxes and \(again.gold) gold")
    }

    func testBoxMoneyClaimAfterTheMemoryOverflowsDoesNotPayAnOldClaimAgain() throws {
        var e = try MoneyLoop.rich()
        XCTAssertNotNil(e.claimBoxMoney(1000, claimID: "old"))
        for i in 0..<(MoneyPacks.rememberLimit + 5) { _ = e.claimBoxMoney(1000, claimID: "fill-\(i)") }
        XCTAssertNil(e.claimBoxMoney(1000, claimID: "old"))
    }

    func testAuctionCashSettlementAfterTheMemoryOverflowsDoesNotPayAnOldClaimAgain() throws {
        var e = try MoneyLoop.rich()
        XCTAssertNotNil(e.settleAuctionCash(500, claimID: "old", label: "Sold at auction"))
        for i in 0..<(MoneyPacks.rememberLimit + 5) { _ = e.settleAuctionCash(500, claimID: "fill-\(i)", label: "Sold at auction") }
        XCTAssertNil(e.settleAuctionCash(500, claimID: "old", label: "Sold at auction"))
    }
}
