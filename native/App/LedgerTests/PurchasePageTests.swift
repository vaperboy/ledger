import XCTest
import StoreKit
import Simulation
@testable import Ledger

@MainActor
final class PurchasePageTests: XCTestCase {
    func testPlusOutlivesItsPeriodOnlyInsideApplesGracePeriod() {
        let end = Date(timeIntervalSince1970: 2_000_000_000)
        XCTAssertEqual(PurchaseManager.graceEnd(state: .inGracePeriod, expires: end), end)
        XCTAssertNil(PurchaseManager.graceEnd(state: .inBillingRetryPeriod, expires: end))
        XCTAssertNil(PurchaseManager.graceEnd(state: .inGracePeriod, expires: nil))
        XCTAssertNil(PurchaseManager.graceEnd(state: .expired, expires: end))
    }

    func testEveryPlanProductOpensItsOwnPage() {
        XCTAssertEqual(PurchasePageRequest.of(.plan(.plusMonthly)), .plan(.plus))
        XCTAssertEqual(PurchasePageRequest.of(.plan(.plusYearly)), .plan(.plus))
        XCTAssertEqual(PurchasePageRequest.of(.plan(.pro)), .plan(.pro))
        XCTAssertEqual(PurchasePageRequest.of(.plan(.proYearly)), .plan(.pro))
        XCTAssertEqual(PurchasePageRequest.of(.plan(.founder)), .plan(.founder))
        XCTAssertEqual(PurchasePageRequest.of(.seasonBundle), .item(.seasonBundle))
        XCTAssertEqual(PurchasePageRequest.of(.seasonLevels), .item(.seasonLevels))
    }

    func testEveryGoldPackAndPassSaysWhatYouGetAndOnWhatTerms() {
        var items: [PurchaseItem] = [.starterPack, .seasonBundle, .seasonLevels]
        items += GoldStore.packs.map { (p: GoldPack) -> PurchaseItem in .goldPack(p.id) }
        for item in items {
            let offer: PurchaseOffer = PurchaseOffer.of(item, firstPurchase: false)
            XCTAssertFalse(offer.gains.isEmpty, "\(item)")
            XCTAssertFalse(offer.terms.isEmpty, "\(item)")
        }
    }

    func testSomethingNotOnSaleTellsYouAndOpensNoPage() {
        let purchases = PurchaseManager(entitlements: Entitlements())
        purchases.request(.seasonBundle)
        XCTAssertNil(purchases.page)
        XCTAssertEqual(purchases.notice?.kind, .failure)
    }

    func testOnlyOnePlaceShowsThePageAndTheResult() {
        XCTAssertTrue(PurchasePageRule.rootShows(covers: 0))
        XCTAssertFalse(PurchasePageRule.rootShows(covers: 1))
        XCTAssertTrue(PurchasePageRule.hostTakesResults(pagesUp: 0))
        XCTAssertFalse(PurchasePageRule.hostTakesResults(pagesUp: 1))
        let purchases = PurchaseManager(entitlements: Entitlements())
        purchases.pageAppeared()
        purchases.pageGone()
        purchases.pageGone()
        XCTAssertEqual(purchases.pagesUp, 0)
    }

    func testASmallQuestionIsACentredCardAndOtherSheetsStayAsAsked() {
        XCTAssertEqual(MBPopupLayer.detent(.fit, priority: .confirm), .card)
        XCTAssertEqual(MBPopupLayer.detent(.fit, priority: .panel), .fit)
        XCTAssertEqual(MBPopupLayer.detent(.page, priority: .panel), .page)
        XCTAssertFalse(MBSheetDetent.page.drags)
        XCTAssertFalse(MBSheetDetent.card.drags)
        XCTAssertTrue(MBSheetDetent.full.drags)
    }
}
