import XCTest
import SwiftUI
@testable import Ledger

@MainActor
final class PopupLookTests: XCTestCase {
    private let backdrop = PlayerLook.forBackground(id: MBSkinCatalog.defaultBackground.id)

    func testAPhoneAppOrCompanyPageKeepsItsOwnColours() {
        let found = MBPopupLook.resolve(palette: MBPalette.inside(.bank), sheet: backdrop, place: .app(.market))
        XCTAssertEqual(found, .app(.bank))
    }

    func testADressedPageKeepsThePlayersLook() {
        let found = MBPopupLook.resolve(palette: MBPalette.dressed(backdrop), sheet: nil, place: .app(.market))
        XCTAssertEqual(found, .player(backdrop))
    }

    func testThePlaceWinsOverAnInheritedSheetLook() {
        let found = MBPopupLook.resolve(palette: .game, sheet: backdrop, place: .app(.land))
        XCTAssertEqual(found, .app(.land))
    }

    func testAPageWithoutAPlaceTakesItsSheetLook() {
        XCTAssertEqual(MBPopupLook.resolve(palette: .game, sheet: backdrop, place: nil), .player(backdrop))
        XCTAssertNil(MBPopupLook.resolve(palette: .game, sheet: nil, place: nil))
    }

    func testACompanyRouteTakesTheCompanysColoursOnAnyTab() {
        let found = MBPopupLook.place(tab: .group, path: [.company(3)], company: { (id: Int) -> MBAppLook? in id == 3 ? .luxury : nil })
        XCTAssertEqual(found, .app(.luxury))
    }

    func testTabsWithoutAnAppUseThePlayersBackdrop() {
        let none: (Int) -> MBAppLook? = { (_: Int) -> MBAppLook? in nil }
        XCTAssertNil(MBPopupLook.place(tab: .company, path: [], company: none))
        XCTAssertNil(MBPopupLook.place(tab: .group, path: [], company: none))
        XCTAssertEqual(MBPopupLook.place(tab: .phone, path: [], company: none), .app(.phoneHome))
        XCTAssertEqual(MBPopupLook.place(tab: .build, path: [], company: none), .app(.land))
    }
}
