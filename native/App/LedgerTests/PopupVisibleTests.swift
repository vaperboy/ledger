import XCTest
import SwiftUI
@testable import Ledger

final class PopupVisibleTests: XCTestCase {

    private func put(_ host: MBPopupHost, _ key: String, _ priority: MBPopupPriority) {
        host.upsert(key: key, priority: priority, draw: .raw, content: { AnyView(EmptyView()) }, onClose: {})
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
}
