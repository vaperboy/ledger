import XCTest
import Simulation
@testable import Ledger

final class StoreOffersTests: XCTestCase {
    private func vault() -> GoldVault { GoldVault(suiteName: "store.offers." + UUID().uuidString, key: "k") }

    func testStarterPackSellsOnceAndPaysItsPrice() async throws {
        let v = vault()
        _ = await v.grant(boxes: [], gold: 1_000)
        let before: Int = await v.state().wallet.available
        let after: StoreState = try await v.buyOffer(.starter, owned: [], paidBoxesAllowed: true)
        XCTAssertEqual(before - after.wallet.available, GoldDeals.starter.price)
        XCTAssertEqual(after.count(.cabinet), 3)
        XCTAssertEqual(after.count(.grand), 1)
        XCTAssertEqual(after.starterBought, true)
        do {
            _ = try await v.buyOffer(.starter, owned: [], paidBoxesAllowed: true)
            XCTFail("the starter pack sold twice")
        } catch { XCTAssertEqual(error as? StoreError, .alreadyBought) }
    }

    func testDealChargesTheDiscountedPriceAndRefusesInventedOnes() async throws {
        let v = vault()
        _ = await v.grant(boxes: [], gold: 1_000)
        let deal: StoreDeal = try XCTUnwrap(GoldDeals.daily(day: SeasonCatalog.today()).first)
        let before: Int = await v.state().wallet.available
        let after: StoreState = try await v.buyOffer(.deal(id: deal.id, price: 1), owned: [], paidBoxesAllowed: true)
        XCTAssertEqual(before - after.wallet.available, deal.price)
        do {
            _ = try await v.buyOffer(.deal(id: "no.such.item", price: 1), owned: [], paidBoxesAllowed: true)
            XCTFail("an unknown deal sold")
        } catch { XCTAssertEqual(error as? StoreError, .unknownItem) }
        do {
            _ = try await v.buyOffer(.deal(id: deal.id, price: deal.price), owned: [deal.id], paidBoxesAllowed: true)
            XCTFail("an owned item sold again")
        } catch { XCTAssertEqual(error as? StoreError, .alreadyOwned) }
    }

    func testItemSetPriceFollowsWhatIsAlreadyOwned() async throws {
        let v = vault()
        _ = await v.grant(boxes: [], gold: 5_000)
        let day: Int = SeasonCatalog.today()
        let set: ItemBundle = try XCTUnwrap(GoldDeals.itemBundles(day: day).first)
        let owned: Set<String> = [set.items[0].id]
        let expected: ItemBundle = try XCTUnwrap(GoldDeals.itemBundle(set.kind, day: day, owned: owned))
        let before: Int = await v.state().wallet.available
        let after: StoreState = try await v.buyOffer(.itemSet(kind: set.kind), owned: owned, paidBoxesAllowed: true)
        XCTAssertEqual(before - after.wallet.available, expected.price)
        XCTAssertLessThan(expected.price, set.price)
    }

    func testServerWithoutDealsDecodesAndOffersNothing() throws {
        let json: String = """
        {"account":"a","serverTime":1,"season":1,"debt":0,"cosmetics":[],"premium":false,"passBonusTiers":0,"passClaims":[],"levelGoldPaid":0,"streak":{"count":0,"best":0,"openedToday":false},"freeMoneyLeft":0,"moneyWeek":{"used":0,"cap":0},"unpaidMoney":[],"imported":false,"importsGold":false}
        """
        let info: ServerStoreInfo = try JSONDecoder().decode(ServerStoreInfo.self, from: Data(json.utf8))
        XCTAssertNil(info.deals)
        XCTAssertNil(info.limited)
        XCTAssertNil(info.itemSets)
        XCTAssertNil(info.starter)
    }
}
