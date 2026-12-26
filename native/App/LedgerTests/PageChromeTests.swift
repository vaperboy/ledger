import XCTest
import SwiftUI
import UIKit
@testable import Ledger

@MainActor
final class PageChromeTests: XCTestCase {
    func testStatusTextFollowsThePageBrightness() {
        XCTAssertTrue(PageChrome.darkStatusText(tab: .build, path: []))
        for tab in [AppTab.phone, .custom, .company, .group] {
            XCTAssertFalse(PageChrome.darkStatusText(tab: tab, path: []), "\(tab)")
        }
        XCTAssertTrue(PageChrome.darkStatusText(tab: .phone, path: [.app(.inbox)]))
        XCTAssertTrue(PageChrome.darkStatusText(tab: .phone, path: [.app(.settings)]))
        XCTAssertFalse(PageChrome.darkStatusText(tab: .phone, path: [.app(.bank)]))
        XCTAssertEqual(PageChrome.darkStatusText(tab: .phone, path: [.findLand(nil)]), MBAppLook.land.isLight)
    }

    func testPagesThatFollowDayAndNightDrawTheirPanelsInTheSameColours() throws {
        let app: URL = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Ledger/Features")
        let walker = try XCTUnwrap(FileManager.default.enumerator(at: app, includingPropertiesForKeys: nil))
        var wrong: [String] = []
        for case let url as URL in walker where url.pathExtension == "swift" {
            let text: String = try String(contentsOf: url, encoding: .utf8)
            for part in text.components(separatedBy: "\nstruct ") + text.components(separatedBy: "\nprivate struct ") {
                let own: String = part.components(separatedBy: "\n}\n").first ?? part
                guard own.contains(".buildPage()") || own.contains(".mbDayNightLook()") else { continue }
                if own.contains("MBAppLook.land.") { wrong.append("\(url.lastPathComponent): a light panel") }
                if own.contains("\\.mbPalette") && (own.contains("palette.surface") || own.contains("palette.look.raised")) {
                    wrong.append("\(url.lastPathComponent): the panel is read from outside the page look")
                }
            }
        }
        XCTAssertEqual(wrong, [])
    }

    func testTheWindowTakesTheStatusTextStyleAgainAfterEveryChange() {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        let view = WindowStyleView()
        window.addSubview(view)
        XCTAssertEqual(window.overrideUserInterfaceStyle, .dark)
        view.style = .light
        XCTAssertEqual(window.overrideUserInterfaceStyle, .light)
        view.style = .dark
        XCTAssertEqual(window.overrideUserInterfaceStyle, .dark)
    }

    func testBarFadeTakesThePageBottomColour() {
        XCTAssertNil(PageChrome.floor(path: []))
        XCTAssertEqual(PageChrome.floor(path: [.findLand(nil)]), MBAppLook.place().raised)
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
        XCTAssertTrue(TalkTray.scrollsAsOnePage(hasTerms: false, hasComposer: false, hasTrack: false))
    }

    func testLargeTextStacksTheProfitCard() {
        XCTAssertFalse(DynamicTypeSize.xxxLarge.isAccessibilitySize)
        XCTAssertTrue(DynamicTypeSize.accessibility1.isAccessibilitySize)
    }

    func testLuxuryTitleNeverBreaksAWord() {
        XCTAssertEqual(LuxuryTitle.lines("Penthouse"), 1)
        XCTAssertEqual(LuxuryTitle.lines("Harbour view penthouse"), 3)
    }

    func testExpectedAndDeliveredWorkNeverReadTheSameWhenTheyDiffer() {
        XCTAssertNotEqual(WorkerProfileBody.standard(0.74, beside: 0.66), WorkerProfileBody.standard(0.66, beside: 0.74))
        XCTAssertEqual(WorkerProfileBody.standard(0.95, beside: 0.10), Words.level(95, scale: .quality))
    }
}
