import XCTest
import GameCore
import Simulation
import Businesses
@testable import Ledger

@MainActor
final class CustomersSummaryTests: XCTestCase {
    private func summary() throws -> CustomersSummary {
        let e = try GameEngine.showcase(wealthy: false)
        let co: Company = try XCTUnwrap(e.state.liveCompanies.first { $0.status == .open })
        return CustomersSummary.make(e, company: co)
    }

    func testWhyTheyLeftShowsTodayBeforeLastWeek() throws {
        var s = try summary()
        s.lost.queueToday = 0
        s.lost.soldOutToday = 0
        s.lost.queueLastWeek = 7
        s.lost.soldOutLastWeek = 3
        XCTAssertFalse(s.leaving.today)
        XCTAssertEqual(s.leaving.total, 10)
        s.lost.queueToday = 2
        XCTAssertTrue(s.leaving.today)
        XCTAssertEqual(s.leaving.total, 2)
    }

    func testTheHeadlineFollowsTheMainReason() throws {
        var s = try summary()
        s.review.enough = true
        s.review.rating = 4.4
        s.lost.queueToday = 9
        s.lost.soldOutToday = 1
        XCTAssertEqual(s.headline, "They like you, not the queue")
        s.lost.queueToday = 1
        s.lost.soldOutToday = 9
        XCTAssertEqual(s.headline, "They like you, but things sell out")
        s.lost.soldOutToday = 0
        s.lost.queueToday = 0
        s.lost.queueLastWeek = 0
        s.lost.soldOutLastWeek = 0
        XCTAssertEqual(s.headline, "Nobody was turned away")
    }

    func testTheNewItemSaysWhatItUses() {
        XCTAssertEqual(NewItemChoice.usesLine([]), "Nothing to buy")
        XCTAssertEqual(NewItemChoice.usesLine(["Oven"]), "Uses the oven you have")
    }
}
