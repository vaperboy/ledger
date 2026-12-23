import XCTest
import SwiftUI
import Simulation
@testable import Ledger

@MainActor
final class StoreWidthTests: XCTestCase {
    private let widths: [CGFloat] = [320, 375, 440]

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
}
