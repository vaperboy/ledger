import XCTest
@testable import Ledger

final class CardGridLayoutTests: XCTestCase {
    private func item(_ id: String, _ kind: MBGridItem.Kind) -> MBGridItem {
        MBGridItem(id: id, span: kind == .half ? .half : .full, kind: kind, priority: 0)
    }

    func testTwoHalvesShareARow() {
        let frames = MBGridLayout.frames(for: [item("a", .half), item("b", .half)], width: 360, oneColumn: false)
        XCTAssertEqual(frames.count, 2)
        XCTAssertEqual(frames[0].minY, frames[1].minY)
        XCTAssertEqual(frames[0].width, (360 - MB.Space.gutter) / 2)
        XCTAssertEqual(frames[1].minX, frames[0].width + MB.Space.gutter)
    }

    func testLoneHalfTakesFullWidth() {
        let frames = MBGridLayout.frames(for: [item("a", .half), item("b", .half), item("c", .half)], width: 360, oneColumn: false)
        XCTAssertEqual(frames[2].width, 360)
        XCTAssertEqual(frames[2].minX, 0)
        XCTAssertGreaterThan(frames[2].minY, frames[0].minY)
    }

    func testOneColumnAtAccessibilitySizes() {
        let items = [item("a", .half), item("b", .half), item("c", .wide)]
        let heights: [CGFloat] = [50, 60, 70]
        let frames = MBGridLayout.frames(for: items, width: 360, oneColumn: true) { (i: Int, _: CGFloat) -> CGFloat in heights[i] }
        XCTAssertTrue(frames.allSatisfy { $0.minX == 0 && $0.width == 360 })
        XCTAssertEqual(frames.map(\.height), [50, 60, 70])
        XCTAssertLessThan(frames[0].minY, frames[1].minY)
    }

    func testTallContentGrowsItsRowInsteadOfOverflowing() {
        let items = [item("a", .half), item("b", .half), item("c", .wide)]
        let frames = MBGridLayout.frames(for: items, width: 360, oneColumn: false) { (i: Int, _: CGFloat) -> CGFloat in i == 1 ? 200 : 20 }
        XCTAssertEqual(frames[0].height, 200)
        XCTAssertEqual(frames[1].height, 200)
        XCTAssertEqual(frames[2].height, 20)
        XCTAssertGreaterThanOrEqual(frames[2].minY, frames[1].maxY)
    }

    func testCardsTakeTheHeightOfTheirContent() {
        let items = [item("a", .hero), item("b", .wide), item("c", .strip), item("d", .half)]
        let frames = MBGridLayout.frames(for: items, width: 360, oneColumn: false) { (i: Int, _: CGFloat) -> CGFloat in 30 }
        XCTAssertEqual(frames.map(\.height), [30, 30, 30, 30])
        XCTAssertEqual(frames[3].maxY, 4 * 30 + 3 * MB.Space.gutter)
    }
}
