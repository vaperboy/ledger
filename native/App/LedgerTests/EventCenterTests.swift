import XCTest
@testable import Ledger

@MainActor
final class EventCenterTests: XCTestCase {
    private func toast(_ text: String) -> MBEvent { .toast(text, tone: .neutral) }

    func testAtMostTwoToastsVisible() {
        let c = MBEventCenter()
        c.post(toast("one"))
        c.post(toast("two"))
        c.post(toast("three"))
        XCTAssertEqual(c.toasts.count, 2)
    }

    func testSameTextWithinThreeSecondsIsOne() {
        let c = MBEventCenter()
        c.post(toast("same"))
        c.post(toast("same"))
        XCTAssertEqual(c.toasts.count, 1)
    }

    func testMoreThanFourWaitingCollapse() {
        let c = MBEventCenter()
        for i in 1...7 { c.post(toast("line \(i)")) }
        XCTAssertEqual(c.toasts.count, 2)
        c.dismissToast(c.toasts[0].id)
        XCTAssertEqual(c.toasts.last?.text, "5 more updates")
    }

    func testHoldBuffersToastsAndCards() {
        let c = MBEventCenter()
        c.hold()
        c.post(toast("held"))
        c.post(MBEvent(level: .card, family: .moneyIn, title: "Paid", text: "In full."))
        XCTAssertEqual(c.toasts.count, 0)
        XCTAssertEqual(c.heldToasts.count, 1)
        XCTAssertTrue(c.cards.isEmpty)
        c.releaseCards()
        XCTAssertEqual(c.cards.count, 1)
    }

    func testShowOutsideCaptureMakesAToast() {
        let store = GameStore()
        store.show("Saved: Sounds", tone: "n")
        XCTAssertEqual(store.events.toasts.count, 1)
    }
}
