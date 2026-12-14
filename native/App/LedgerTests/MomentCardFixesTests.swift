import XCTest
@testable import Ledger

final class MomentCardFixesTests: XCTestCase {
    func testAMomentWithoutWellTextHasNoEmptyWellAndIsShorter() {
        let bare = MBMomentContent(tag: "t", headline: "Loan approved", leftName: "You", figureLabel: "Contract value", figure: .money(110_120, currencyCode: "GBP"), copy: "text")
        XCTAssertFalse(bare.hasWell)
        var withWell = bare
        withWell.wellLeft = "Left"
        XCTAssertTrue(withWell.hasWell)
        XCTAssertLessThan(bare.cardHeight, withWell.cardHeight)
    }

    func testAMomentWithATermKeepsItsWell() {
        var content = MBMomentContent(tag: "t", headline: "h", leftName: "You", figureLabel: "l", figure: .none, copy: "c")
        content.term = MBMomentContent.Term(done: 1, total: 12)
        XCTAssertTrue(content.hasWell)
    }
}
