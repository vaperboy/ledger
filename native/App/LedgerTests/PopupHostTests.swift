import XCTest
import SwiftUI
@testable import Ledger

final class PopupHostTests: XCTestCase {

    private func put(_ host: MBPopupHost, _ key: String, _ priority: MBPopupPriority = .panel) {
        host.upsert(key: key, priority: priority, draw: .raw, area: .home, content: { AnyView(EmptyView()) }, onClose: {})
    }

    private func keys(_ entries: [MBPopupEntry]) -> Set<String> {
        Set(entries.map { (e: MBPopupEntry) -> String in e.key })
    }

    private func visible(_ entries: [MBPopupEntry]) -> String? {
        let items: [MBPopupQueue.Item] = entries.map { (e: MBPopupEntry) -> MBPopupQueue.Item in e.item }
        return MBPopupQueue.visible(items)
    }

    @MainActor func testEveryKindOfPopupTakesTheChosenBackdropsColours() {
        let host = MBPopupHost()
        let chosen: PlayerLook = PlayerLook.forBackground(id: PlayerLook.equippedBackgroundID())
        for (i, p) in MBPopupPriority.allCases.enumerated() { put(host, "p\(i)", p) }
        for e in host.entries.values { XCTAssertEqual(MBPopupLayer.look(of: e), chosen, e.key) }
    }

    @MainActor func testAPopupInsideAPhoneAppKeepsThatAppsColours() throws {
        let host = MBPopupHost()
        host.upsert(key: "app", priority: .alert, draw: .raw, area: .home, phone: .phoneHome, content: { AnyView(EmptyView()) }, onClose: {})
        XCTAssertNil(MBPopupLayer.look(of: try XCTUnwrap(host.entries["app"])))
    }

    func testEntriesGetIncreasingArrivalNumbers() {
        let host = MBPopupHost()
        put(host, "a")
        put(host, "b")
        XCTAssertLessThan(host.entries["a"]?.seq ?? Int.max, host.entries["b"]?.seq ?? 0)
    }

    func testRegisteringTheSameKeyAgainKeepsItsPlaceInTheQueue() {
        let host = MBPopupHost()
        put(host, "n1", .notice)
        put(host, "n2", .notice)
        let first: Int = host.entries["n1"]?.seq ?? -1
        put(host, "n1", .notice)
        XCTAssertEqual(host.entries["n1"]?.seq, first)
        XCTAssertEqual(visible(host.drawnEntries()), "n1")
    }

    func testRemovedAndRaisedAgainGoesToTheBackOfTheQueue() {
        let host = MBPopupHost()
        put(host, "n1", .notice)
        put(host, "n2", .notice)
        host.remove("n1")
        put(host, "n1", .notice)
        XCTAssertEqual(visible(host.drawnEntries()), "n2")
    }

    func testAPopupRaisedWhileAnotherIsOpenWaitsByPriority() {
        let host = MBPopupHost()
        put(host, "panel", .panel)
        put(host, "notice", .notice)
        XCTAssertEqual(visible(host.drawnEntries()), "notice")
        host.remove("notice")
        XCTAssertEqual(visible(host.drawnEntries()), "panel")
    }

    func testAConfirmRaisedFromAPanelShowsAboveItAndThePanelComesBack() {
        let host = MBPopupHost()
        put(host, "panel", .panel)
        put(host, "confirm", .confirm)
        XCTAssertEqual(visible(host.drawnEntries()), "confirm")
        host.remove("confirm")
        XCTAssertEqual(visible(host.drawnEntries()), "panel")
    }

    func testTwoPanelsAreAStackAndTheOlderOneStaysRegistered() {
        let host = MBPopupHost()
        put(host, "profile", .panel)
        put(host, "discussion", .panel)
        XCTAssertEqual(visible(host.drawnEntries()), "discussion")
        XCTAssertEqual(keys(host.drawnEntries()), ["profile", "discussion"])
    }

    func testANestedHostClaimsTheHostAboveAndDrawsItsPopupsOnce() {
        let root = MBPopupHost()
        let sheet = MBPopupHost()
        put(root, "notice", .notice)
        put(sheet, "form", .panel)
        XCTAssertEqual(keys(root.drawnEntries()), ["notice"])
        sheet.attach(to: root)
        XCTAssertEqual(root.claims, 1)
        XCTAssertTrue(root.drawnEntries().isEmpty, "the root layer draws nothing while a sheet is open")
        XCTAssertEqual(keys(sheet.drawnEntries()), ["notice", "form"], "the sheet's layer draws its own and the root's")
        XCTAssertEqual(visible(sheet.drawnEntries()), "notice")
    }

    func testClosingTheSheetGivesTheRootItsPopupsBack() {
        let root = MBPopupHost()
        let sheet = MBPopupHost()
        put(root, "notice", .notice)
        sheet.attach(to: root)
        sheet.detach()
        XCTAssertEqual(root.claims, 0)
        XCTAssertEqual(keys(root.drawnEntries()), ["notice"])
        XCTAssertEqual(keys(sheet.drawnEntries()), [])
    }

    func testAttachingTwiceClaimsOnceAndDetachingTwiceReleasesOnce() {
        let root = MBPopupHost()
        let sheet = MBPopupHost()
        sheet.attach(to: root)
        sheet.attach(to: root)
        XCTAssertEqual(root.claims, 1)
        sheet.detach()
        sheet.detach()
        XCTAssertEqual(root.claims, 0)
    }

    func testTwoSheetsKeepTheClaimUntilBothAreClosed() {
        let root = MBPopupHost()
        let a = MBPopupHost()
        let b = MBPopupHost()
        a.attach(to: root)
        b.attach(to: root)
        XCTAssertEqual(root.claims, 2)
        a.detach()
        XCTAssertTrue(root.drawnEntries().isEmpty)
        b.detach()
        put(root, "x")
        XCTAssertEqual(keys(root.drawnEntries()), ["x"])
    }

    func testASheetInsideASheetStillDrawsTheRootPopupsOnce() {
        let root = MBPopupHost()
        let outer = MBPopupHost()
        let inner = MBPopupHost()
        put(root, "notice", .notice)
        put(outer, "outerForm")
        outer.attach(to: root)
        inner.attach(to: outer)
        XCTAssertTrue(root.drawnEntries().isEmpty)
        XCTAssertTrue(outer.drawnEntries().isEmpty)
        XCTAssertEqual(keys(inner.drawnEntries()), ["notice", "outerForm"])
    }

    func testASheetThatVanishesWithoutOnDisappearGivesTheClaimBack() {
        let root = MBPopupHost()
        var sheet: MBPopupHost? = MBPopupHost()
        sheet?.attach(to: root)
        XCTAssertEqual(root.claims, 1)
        sheet = nil
        let settled = expectation(description: "claim released")
        DispatchQueue.main.async { DispatchQueue.main.async { settled.fulfill() } }
        wait(for: [settled], timeout: 2)
        XCTAssertEqual(root.claims, 0)
        XCTAssertNil(sheet)
    }

    func testAHostCannotClaimItself() {
        let host = MBPopupHost()
        host.attach(to: host)
        XCTAssertEqual(host.claims, 0)
    }

    func testCloseInATallPopupPopsOnePageFirstAndClosesAtTheRoot() {
        XCTAssertEqual(MBPopupStep.forClose(pagesPushed: 2), .popPage)
        XCTAssertEqual(MBPopupStep.forClose(pagesPushed: 1), .popPage)
        XCTAssertEqual(MBPopupStep.forClose(pagesPushed: 0), .closePopup)
    }

    func testASheetClosesOnALongOrFastDragDown() {
        XCTAssertFalse(MBSheetDrag.dismisses(translation: 40, predictedEnd: 90))
        XCTAssertTrue(MBSheetDrag.dismisses(translation: 120, predictedEnd: 130))
        XCTAssertTrue(MBSheetDrag.dismisses(translation: 60, predictedEnd: 400))
        XCTAssertFalse(MBSheetDrag.dismisses(translation: -200, predictedEnd: -300))
        XCTAssertEqual(MBSheetDrag.offset(translation: -50), 0)
        XCTAssertEqual(MBSheetDrag.offset(translation: 100), 90, accuracy: 0.001)
    }
}
