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

    func testWhyTheyLeftShowsLastWeekAndFallsBackToToday() throws {
        var s = try summary()
        s.lost.queueToday = 2
        s.lost.soldOutToday = 0
        s.causes = [LostCause(kind: .queue, count: 7), LostCause(kind: .price, count: 3)]
        XCTAssertFalse(s.leaving.today)
        XCTAssertEqual(s.leaving.total, 10)
        s.causes = []
        XCTAssertTrue(s.leaving.today)
        XCTAssertEqual(s.leaving.total, 2)
    }

    func testWhyTheyLeftShowsTodayBeforeLastWeek() throws {
        var s = try summary()
        s.causes = []
        s.lost.queueLastWeek = 7
        s.lost.soldOutLastWeek = 3
        s.lost.queueToday = 2
        s.lost.soldOutToday = 0
        XCTAssertTrue(s.leaving.today)
        XCTAssertEqual(s.leaving.total, 2)
    }

    func testTheHeadlineFollowsTheMainReason() throws {
        var s = try summary()
        s.review.enough = true
        s.review.rating = 4.4
        s.lost.queueToday = 0
        s.lost.soldOutToday = 0
        s.causes = [LostCause(kind: .queue, count: 9), LostCause(kind: .soldOut, count: 1)]
        XCTAssertEqual(s.headline, "They like you, not the queue")
        s.causes = [LostCause(kind: .queue, count: 1), LostCause(kind: .price, count: 9)]
        XCTAssertEqual(s.headline, "They like you, not the price")
        s.causes = []
        XCTAssertEqual(s.headline, "Nobody was turned away")
    }

    func testTheRingSharesAddUp() {
        let parts = CustomersSummary.whoBuysSegments(consumerShare: 0.7)
        XCTAssertEqual(parts.map(\.id), ["People", "Businesses"])
        XCTAssertEqual(parts.reduce(0) { $0 + $1.share }, 1, accuracy: 0.0001)
    }

    func testTheNewItemSaysWhatItUses() {
        XCTAssertEqual(NewItemChoice.supplierLine([]), "No supplier yet")
        XCTAssertEqual(NewItemChoice.usesLine([]), "Nothing to buy")
        XCTAssertEqual(NewItemChoice.usesLine(["Oven"]), "Uses the oven you have")
    }
}
