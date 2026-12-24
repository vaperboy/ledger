import XCTest
import SwiftUI
import Simulation
@testable import Ledger

@MainActor
final class StoreWidthTests: XCTestCase {
    private let widths: [CGFloat] = [320, 375, 390, 402, 440]

    private func assertFits<V: View>(_ view: V, _ name: String, file: StaticString = #filePath, line: UInt = #line) {
        for width in widths {
            let size = UIHostingController(rootView: view).sizeThatFits(in: CGSize(width: width, height: 10_000))
            XCTAssertLessThanOrEqual(size.width, width + 0.5, "\(name) at \(width)", file: file, line: line)
        }
    }

    private func hero(_ boxes: [EventBox]) -> StoreHero {
        StoreHero(boxes: boxes, next: nil, paidAllowed: true, selected: .eventElite,
                  select: { _ in }, open: { _ in }, see: { _ in }, prize: { _ in }, info: {})
    }

    private var purchases: PurchaseManager { PurchaseManager(entitlements: Entitlements()) }

    func testRaysTakeNoRoom() {
        assertFits(ZStack { MBStoreRays(color: .white, size: 760) }, "rays")
    }

    func testEventHeroFits() throws {
        let boxes = EventBoxes.current()
        try XCTSkipIf(boxes.isEmpty, "No event is running today")
        assertFits(hero(boxes), "event hero")
    }

    func testQuietHeroFits() {
        assertFits(hero([]), "quiet hero")
    }

    func testLookShelfFits() {
        assertFits(StoreLookShelf(tryOn: { _ in }), "look shelf")
    }

    func testGoldShelfFits() {
        assertFits(StoreGoldShelf().environment(purchases), "gold shelf")
    }

    func testPassShelfFits() {
        let offer = OfferSummary(kind: .pass, title: "Season pass", fact: "30 days left in this season")
        assertFits(StorePassShelf(offer: offer, openPass: {}).environment(purchases), "pass shelf")
    }

    func testReadyBoxesFitAndTheHeroStaysShort() throws {
        assertFits(StoreReadyBoxes(stock: BoxKind.allCases, openAll: {}, see: { _ in }), "ready boxes")
        let boxes = EventBoxes.current()
        try XCTSkipIf(boxes.isEmpty, "No event is running today")
        var view = hero(boxes)
        view.stock = BoxKind.allCases
        let size = UIHostingController(rootView: view).sizeThatFits(in: CGSize(width: 390, height: 10_000))
        XCTAssertLessThanOrEqual(size.height, 740, "event hero with ready boxes")
    }

    func testItemTileFitsAThirdOfANarrowPhone() throws {
        let item = try XCTUnwrap(GoldCosmetics.all.first?.item)
        let tile = StoreItemTile(reward: item, rarity: .legendary, price: 99_999, was: 199_999, action: {})
        let size = UIHostingController(rootView: tile).sizeThatFits(in: CGSize(width: 89, height: 10_000))
        XCTAssertLessThanOrEqual(size.width, 89.5, "item tile at 320")
    }

    func testBoxAndFreeGoldShelvesFit() {
        assertFits(StoreBoxesShelf(title: "Boxes", kinds: StoreOdds.family(.cabinet), see: { _ in }), "boxes shelf")
        assertFits(StoreFreeGoldSection(openPass: {}, openLevels: {}, openFriends: {}), "free gold list")
    }

    func testEditorPreviewStaysSmallEnoughForTheRows() {
        for room: CGFloat in [360, 500, 620, 700] {
            let preview = LookEditorMetrics.previewHeight(room: room)
            XCTAssertLessThanOrEqual(preview + 46 + 44 + 80, room, "rows and choices fit in \(room)")
        }
        XCTAssertEqual(LookEditorMetrics.previewScale(natural: 372, height: 186), 0.5)
        XCTAssertEqual(LookEditorMetrics.previewScale(natural: 120, height: 232), 1)
    }
}
