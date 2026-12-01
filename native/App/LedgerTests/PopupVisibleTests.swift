import XCTest
import SwiftUI
@testable import Ledger

final class PopupVisibleTests: XCTestCase {

    private func put(_ host: PopupHost, _ key: String, _ priority: PopupPriority) {
        host.upsert(key: key, priority: priority, draw: .raw, content: { AnyView(EmptyView()) }, onClose: {})
    }

    func testReportShowsBeforeCelebration() {
        let host = PopupHost()
        put(host, "report-week", .report)
        put(host, "celebration-trophy", .celebration)
        let items: [PopupQueue.Item] = host.drawnEntries().map { (e: PopupEntry) -> PopupQueue.Item in e.item }
        XCTAssertEqual(PopupQueue.visible(items), "report-week")
    }

    func testOnlyTheVisibleEntryIsDrawn() {
        let host = PopupHost()
        put(host, "report-week", .report)
        put(host, "celebration-trophy", .celebration)
        XCTAssertEqual(PopupHostLayer.drawnKeys(host), ["report-week"])
    }
}
