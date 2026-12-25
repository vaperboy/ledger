import XCTest
import SwiftUI
import UIKit
import GameCore
import Businesses
import Simulation
@testable import Ledger

@MainActor
final class PlainCountsTests: XCTestCase {
    func testSalesADayComesFromTheSameUnitsAsTheProductRow() {
        XCTAssertEqual(CustomersSummary.salesADay(units: [77], lastWeek: 70), 11)
        XCTAssertEqual(CustomersSummary.salesADay(units: [], lastWeek: 70), 10)
    }

    func testNoSalesDrawsNoColouredRing() {
        XCTAssertTrue(CustomersSummary.whoBuysRing(kind: .mixed, consumerShare: 0.7, salesADay: 0).isEmpty)
        XCTAssertEqual(CustomersSummary.whoBuysLines(kind: .consumers, consumerShare: 1, salesADay: 0), ["Who usually buys here", "No sales yet"])
    }

    func testAConsumersOnlyTradeShowsNoHundredPercent() {
        XCTAssertTrue(CustomersSummary.whoBuysRing(kind: .consumers, consumerShare: 1, salesADay: 11).isEmpty)
        XCTAssertFalse(CustomersSummary.whoBuysLines(kind: .consumers, consumerShare: 1, salesADay: 11).joined().contains("%"))
        let mixed: [CustomersSummary.WhoBuysSegment] = CustomersSummary.whoBuysRing(kind: .mixed, consumerShare: 0.7, salesADay: 11)
        XCTAssertEqual(mixed.count, 2)
        XCTAssertEqual(mixed.reduce(0) { $0 + $1.share }, 1, accuracy: 0.0001)
    }

    func testOneCustomerIsNotCalledCustomers() {
        XCTAssertEqual(CompanyHourWords.row(9, customers: 1, staff: nil), "9:00: 1 customer")
        XCTAssertEqual(CompanyHourWords.row(9, customers: 2, staff: 1), "9:00: 2 customers, 1 staff")
    }

    func testAnEmptyShelfIsSaidAsSoldOut() throws {
        let e = try GameEngine.showcase(wealthy: false)
        let found: CustomerHours? = e.state.liveCompanies.lazy.compactMap { (co: Company) -> CustomerHours? in e.customerHours(companyID: co.id) }.first
        var h: CustomerHours = try XCTUnwrap(found)
        h.turnedAway = 0
        h.soldOut = 4
        XCTAssertTrue(CompanyHourWords.line(h).contains("4 customers found it sold out."))
        XCTAssertFalse(CompanyHourWords.line(h).contains("turned away"))
        XCTAssertFalse(CompanyHourWords.line(h).contains("Everyone"))
    }

    func testStaffDigitsAreThinnedWhenThereIsNoRoom() {
        XCTAssertEqual(CompanyHourWords.staffDigits(2, hour: 10, from: 9, columns: 10, limit: 14), "2")
        XCTAssertEqual(CompanyHourWords.staffDigits(2, hour: 10, from: 9, columns: 18, limit: 14), "")
        XCTAssertEqual(CompanyHourWords.staffDigits(2, hour: 12, from: 9, columns: 18, limit: 14), "2")
    }

    func testThePhoneSaysWhatMovedInPlainWords() {
        XCTAssertTrue(PhoneHomeSummary.dayLine(1).contains("week"))
        let share: String = PhoneHomeSummary.moverDetail(.marketShare, "Gym \u{00B7} London")
        XCTAssertTrue(share.contains("share"))
        XCTAssertTrue(share.contains("customers"))
        XCTAssertFalse(share.contains("mover"))
        XCTAssertFalse(share.contains("pts"))
    }

    func testOneHiddenCostGetsNoButton() {
        XCTAssertFalse(CompanyCostsCard.offersMore(6))
        XCTAssertEqual(CompanyCostsCard.shownFolded(6), 6)
        XCTAssertTrue(CompanyCostsCard.offersMore(12))
        XCTAssertEqual(CompanyCostsCard.shownFolded(12), 5)
    }

    func testTheHiddenSideOfAFoldTakesNoRoom() {
        let short = Color.clear.frame(width: 100, height: 50)
        let tall = Color.clear.frame(width: 100, height: 200)
        let folded = UIHostingController(rootView: mbFold(false, outgoing: short, incoming: tall)).sizeThatFits(in: CGSize(width: 320, height: 10_000))
        XCTAssertEqual(folded.height, 50, accuracy: 1)
        let open = UIHostingController(rootView: mbFold(true, outgoing: tall, incoming: short)).sizeThatFits(in: CGSize(width: 320, height: 10_000))
        XCTAssertEqual(open.height, 50, accuracy: 1)
    }

    func testTheCardRatingIsReadAsARating() {
        let face = CompanyFace(name: "Oakley", detail: "Cafe in Leeds", tradeID: "cafe", logoID: "", hue: "", mark: "O", backdropID: "", rating: "3.1")
        XCTAssertEqual(CompanyCardFace.spoken(face), "Oakley, Cafe in Leeds, Rated 3.1 of 5")
    }
}
