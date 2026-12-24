import XCTest
import SwiftUI
@testable import Ledger

@MainActor
final class PageChromeTests: XCTestCase {
    func testStatusTextFollowsThePageBrightness() {
        XCTAssertTrue(PageChrome.darkStatusText(tab: .build, path: [], ownLight: false))
        XCTAssertFalse(PageChrome.darkStatusText(tab: .phone, path: [], ownLight: true))
        XCTAssertFalse(PageChrome.darkStatusText(tab: .custom, path: [], ownLight: true))
        XCTAssertTrue(PageChrome.darkStatusText(tab: .company, path: [], ownLight: true))
        XCTAssertFalse(PageChrome.darkStatusText(tab: .company, path: [], ownLight: false))
        XCTAssertEqual(PageChrome.darkStatusText(tab: .phone, path: [.findLand(nil)], ownLight: false), MBAppLook.land.isLight)
    }

    func testBarFadeTakesThePageBottomColour() {
        XCTAssertNil(PageChrome.floor(path: []))
        XCTAssertEqual(PageChrome.floor(path: [.findLand(nil)]), MBAppLook.land.raised)
        XCTAssertEqual(PageChrome.floor(path: [.app(.bank)]), MBAppLook.bankSheet.ground)
        XCTAssertNil(PageChrome.floor(path: [.app(.bank)], offSheet: true))
        XCTAssertEqual(PageChrome.floor(path: [.app(.bank), .loanTalk(nil)]), MBAppLook.bankSheet.well)
        let plain = TabShades(bar: .black, ink: .white, accent: .white, accentInk: .black, ground: .black)
        XCTAssertEqual(plain.floor, plain.ground)
        XCTAssertEqual(TabShades.blend(plain, TabShades(bar: .black, ink: .white, accent: .white, accentInk: .black, ground: .black, floor: .white), 1).floor, .white)
    }

    func testTradeLogosStandOnALightPlate() {
        let plate = TabTint(Color(hex: CompanyCrest.plateHex))
        let ink = TabTint(Color(hex: 0x241E17))
        XCTAssertTrue(CompanyCrest.platesLight(hasPicture: true))
        XCTAssertFalse(CompanyCrest.platesLight(hasPicture: false))
        XCTAssertGreaterThanOrEqual(ink.contrast(plate), 7)
        XCTAssertLessThan(ink.contrast(TabTint(MB.portraitWell)), 1.5)
    }

    func testStoreRowsNeverLeaveALonelyTile() {
        for count in 2...6 {
            XCTAssertNotEqual(count % StoreGrid.columns(count: count, most: 3), 1, "\(count)")
        }
        XCTAssertEqual(StoreGrid.columns(count: 4, most: 3), 2)
    }

    func testTalkOptionsTakeOnlyTheHeightTheyNeed() {
        XCTAssertEqual(TalkFit.height(ideal: 120, cap: 300), 120)
        XCTAssertEqual(TalkFit.height(ideal: 500, cap: 300), 300)
        XCTAssertEqual(TalkFit.height(ideal: 500, cap: nil), 500)
    }

    func testLargeTextStacksTheProfitCard() {
        XCTAssertFalse(HomeProfitCard.stacks(.xxxLarge))
        XCTAssertTrue(HomeProfitCard.stacks(.accessibility1))
    }

    func testLuxuryTitleNeverBreaksAWord() {
        XCTAssertEqual(LuxuryTitle.lines("Penthouse"), 1)
        XCTAssertEqual(LuxuryTitle.lines("Harbour view penthouse"), 3)
    }

    func testExpectedAndDeliveredWorkNeverReadTheSameWhenTheyDiffer() {
        XCTAssertNotEqual(WorkerProfileSheet.standard(0.74, beside: 0.66), WorkerProfileSheet.standard(0.66, beside: 0.74))
        XCTAssertEqual(WorkerProfileSheet.standard(0.95, beside: 0.10), Words.level(95, scale: .quality))
    }
}
