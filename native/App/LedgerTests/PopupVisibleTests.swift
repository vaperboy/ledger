import XCTest
import SwiftUI
@testable import Ledger

final class PopupVisibleTests: XCTestCase {

    private func put(_ host: MBPopupHost, _ key: String, _ priority: MBPopupPriority) {
        host.upsert(key: key, priority: priority, draw: .raw, area: .home, content: { AnyView(EmptyView()) }, onClose: {})
    }

    func testReportShowsBeforeCelebration() {
        let host = MBPopupHost()
        put(host, "report-week", .report)
        put(host, "celebration-trophy", .celebration)
        let items: [MBPopupQueue.Item] = host.drawnEntries().map { (e: MBPopupEntry) -> MBPopupQueue.Item in e.item }
        XCTAssertEqual(MBPopupQueue.visible(items), "report-week")
    }

    func testOnlyTheVisibleEntryIsDrawn() {
        let host = MBPopupHost()
        put(host, "report-week", .report)
        put(host, "celebration-trophy", .celebration)
        XCTAssertEqual(MBPopupLayer.drawnKeys(host), ["report-week"])
    }

    func testConfirmRaisedFromASheetDrawsOverThatSheet() {
        let host = MBPopupHost()
        put(host, "item-marketing", .panel)
        put(host, "confirm-spend", .confirm)
        XCTAssertEqual(MBPopupLayer.drawnKeys(host), ["item-marketing", "confirm-spend"])
    }

    func testSheetOpenedFromASheetKeepsItsParentBeneath() {
        let host = MBPopupHost()
        put(host, "item-marketing", .panel)
        put(host, "item-note", .panel)
        XCTAssertEqual(MBPopupLayer.drawnKeys(host), ["item-marketing", "item-note"])
        put(host, "confirm-spend", .confirm)
        XCTAssertEqual(MBPopupLayer.drawnKeys(host), ["item-marketing", "item-note", "confirm-spend"])
    }
}
