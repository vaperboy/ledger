import XCTest
import CoreGraphics
@testable import Ledger

final class LuxuryStyleTests: XCTestCase {
    func testTheShelfShowsEveryPieceAfterTheFirstExactlyOnce() {
        for count in 0...12 {
            for wides in [true, false] {
                let shown: [Int] = LuxuryShelf.rows(count: count, wides: wides).flatMap { $0.indices }
                XCTAssertEqual(shown, Array(1..<max(count, 1)))
            }
        }
        XCTAssertEqual(LuxuryShelf.rows(count: 6, wides: true).map { $0.wide }, [false, true, false])
        XCTAssertFalse(LuxuryShelf.rows(count: 9, wides: false).contains { $0.wide })
    }

    func testAPieceThatIsNotAffordableSaysSoBeforeTheButton() {
        XCTAssertEqual(LuxuryBuyNote.text(open: false, threshold: "A", cashText: "B", shortBy: "C", refusal: nil), "Buying opens at a net worth of A.")
        XCTAssertEqual(LuxuryBuyNote.text(open: true, threshold: "A", cashText: "B", shortBy: "C", refusal: "R"), "Not affordable yet: your cash is B, C short.")
        XCTAssertEqual(LuxuryBuyNote.text(open: true, threshold: "A", cashText: "B", shortBy: nil, refusal: "R"), "R")
        XCTAssertNil(LuxuryBuyNote.text(open: true, threshold: "A", cashText: "B", shortBy: nil, refusal: nil))
    }

    func testTheVaultSaysWhatAPieceIsDoing() {
        XCTAssertEqual(LuxuryShelf.useLine(use: "museum", earnsText: nil), "On loan to the museum")
        XCTAssertEqual(LuxuryShelf.useLine(use: "", earnsText: "X"), "Kept for yourself \u{00B7} earns X a month")
    }

    func testAPictureIsNeverStretchedPastOneAndAHalfTimes() {
        let box = CGSize(width: 393, height: LuxuryFit.coverHeight)
        for pixels in [CGSize(width: 384, height: 384), CGSize(width: 1000, height: 490), CGSize(width: 878, height: 655)] {
            let shown: CGSize = LuxuryFit.shown(pixels: pixels, box: box, scale: 3)
            XCTAssertLessThanOrEqual(shown.width * 3 / pixels.width, LuxuryFit.reach + 0.001)
            XCTAssertLessThanOrEqual(shown.height * 3 / pixels.height, LuxuryFit.reach + 0.001)
            XCTAssertLessThanOrEqual(shown.width, box.width)
            XCTAssertEqual(shown.width / shown.height, pixels.width / pixels.height, accuracy: 0.01)
        }
        XCTAssertEqual(LuxuryFit.shown(pixels: CGSize(width: 1200, height: 1700), box: box, scale: 3), box)
    }

    func testTheFrontPieceHasAPictureAsWideAsThePhone() {
        XCTAssertFalse(LuxuryFit.spans(pixels: CGSize(width: 384, height: 384), width: 402, scale: 3))
        XCTAssertTrue(LuxuryFit.spans(pixels: CGSize(width: 878, height: 655), width: 402, scale: 3))
        XCTAssertTrue(LuxuryFit.spans(pixels: CGSize(width: 1000, height: 490), width: 440, scale: 3))
        XCTAssertFalse(LuxuryFit.spans(pixels: nil, width: 402, scale: 3))
    }

    func testTheCategoryTabsUseShortWords() {
        let tabs: [String] = LuxuryShelf.tabs(["cars", "watches", "art", "yachts", "jets", "homes", "estates"])
        XCTAssertEqual(tabs.map { LuxuryShelf.tabTitle($0, name: $0) }, ["All", "Watches", "Cars", "Art", "Homes", "Yachts", "Jets", "Estates"])
        XCTAssertEqual(LuxuryShelf.tabTitle("watches", name: "Watches and jewellery"), "Watches")
    }

    func testTheCoverLeavesRoomForThePieces() {
        XCTAssertTrue((440...480).contains(LuxuryFit.coverHeight))
    }
}
