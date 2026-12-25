import XCTest
import OnlineLogic
import Simulation

final class AccountNeedsTests: XCTestCase {
    func testAGuestPlaysTheTutorialAndTheFirstCompanyWithoutAnAccount() {
        let own: [PlayAction] = [.playDay, .tutorial, .foundCompany, .runCompany, .hireStaff, .buyStock, .buyEquipment, .firstPremises, .borrow, .insure, .localShares,
                                 .dealerHome, .missions, .earnGold, .localSave, .buyPlan]
        for action in own { XCTAssertFalse(AccountNeeds.stops(action, guest: true), action.rawValue) }
        XCTAssertEqual(Set(AccountNeeds.shared), Set(PlayAction.allCases).subtracting(own))
    }

    func testEverythingSharedStopsAGuestAndNobodyElse() {
        for action in AccountNeeds.shared {
            XCTAssertTrue(AccountNeeds.stops(action, guest: true), action.rawValue)
            XCTAssertFalse(AccountNeeds.stops(action, guest: false), action.rawValue)
        }
        XCTAssertTrue(AccountNeeds.shared.contains(.buyWithMoney))
        XCTAssertTrue(AccountNeeds.shared.contains(.cityPlace))
    }

    func testAGuestBuysEveryPlanAndNothingThatFillsAnAccount() {
        for product in LedgerProduct.allCases { XCTAssertFalse(AccountNeeds.stops(PurchaseItem.plan(product).playAction, guest: true), product.rawValue) }
        var held: [PurchaseItem] = [.seasonBundle, .seasonLevels]
        held += GoldStore.packs.map { (p: GoldPack) -> PurchaseItem in .goldPack(p.id) }
        for item in held {
            XCTAssertTrue(AccountNeeds.stops(item.playAction, guest: true), PurchaseCatalog.productID(item))
            XCTAssertFalse(AccountNeeds.stops(item.playAction, guest: false), PurchaseCatalog.productID(item))
        }
    }

    func testOnlyTheFirstPremisesOfACompanyAreRentedWithoutAnAccount() {
        XCTAssertEqual(AccountNeeds.cityAction(hasPremises: false, renting: true), .firstPremises)
        XCTAssertEqual(AccountNeeds.cityAction(hasPremises: true, renting: true), .cityPlace)
        XCTAssertEqual(AccountNeeds.cityAction(hasPremises: false, renting: false), .cityPlace)
    }

    func testEveryOnceOnlyWriteNeedsAnAccountEvenWhenItsNameIsNew() {
        XCTAssertEqual(AccountNeeds.action(op: "city_buy"), .cityPlace)
        XCTAssertEqual(AccountNeeds.action(op: "place_bid"), .auction)
        XCTAssertEqual(AccountNeeds.action(op: "funding_pledge"), .funding)
        XCTAssertEqual(AccountNeeds.action(op: "something_later"), .sharedDeal)
        for op in ["city_buy", "place_bid", "funding_pledge", "place_live_order", "something_later"] {
            XCTAssertTrue(AccountNeeds.needsAccount(AccountNeeds.action(op: op)), op)
        }
    }

    func testBackgroundCallsNeverAskForAnAccount() {
        for call in ["track_events", "register_device", "heartbeat", "report_crash", "store_state", "push_plan", "save_game", "sync_player_account", "claim_device",
                     "claim_mission_gold", "claim_level_gold", "claim_login_day", "hold_start_choices", "my_friends", "chat_unread", "city_register", "city_mine"] {
            XCTAssertNil(AccountNeeds.action(call: call), call)
        }
    }
}
