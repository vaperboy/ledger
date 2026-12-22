import SwiftUI
import XCTest
@testable import Ledger

@MainActor
final class PhoneStyleTests: XCTestCase {
    private let tokens: [Color] = [MB.ink, MB.inkBright, MB.inkSoft, MB.inkFaint, MB.brass, MB.brassHi, MB.litBrass, MB.brassInk, MB.well, MB.hair]

    func testOutsideThePhoneThePaletteChangesNothing() {
        XCTAssertEqual(EnvironmentValues().mbPalette, .game)
        for token in tokens {
            XCTAssertEqual(MBPalette.game.ink(token, PhoneApp.bank.mbAccent), token)
        }
        XCTAssertEqual(MBPalette.game.ground, MB.ground)
        XCTAssertEqual(MBPalette.game.well, MB.well)
        XCTAssertEqual(MBPalette.game.hair, MB.hair)
    }

    func testInsideThePhoneInksAndGoldFollowThePhone() {
        let accent: MBAccent = PhoneApp.bank.mbAccent
        XCTAssertEqual(MBPalette.phone.ink(MB.ink, accent), MB.phoneInk)
        XCTAssertEqual(MBPalette.phone.ink(MB.inkFaint, accent), MB.phoneInkSoft)
        XCTAssertEqual(MBPalette.phone.ink(MB.brass, accent), accent.color)
        XCTAssertEqual(MBPalette.phone.ink(MB.brassInk, accent), accent.ink)
        XCTAssertEqual(MBPalette.phone.ink(MB.gain, accent), MB.gain)
        XCTAssertEqual(MBPalette.phone.ink(MB.loss, accent), MB.loss)
    }

    func testEveryPhoneRouteWearsItsAppsAccent() {
        XCTAssertEqual(NavRoute.app(.bank).phoneApp, .bank)
        XCTAssertEqual(NavRoute.loanTalk(nil).phoneApp, .bank)
        XCTAssertEqual(NavRoute.market.phoneApp, .market)
        XCTAssertNil(NavRoute.franchises.phoneApp)
    }

    func testDraggingTheChartPicksTheNearestDay() {
        let plot = CGRect(x: 6, y: 10, width: 300, height: 90)
        XCTAssertEqual(MBGlowChart.pick(x: 6, plot: plot, count: 31), 0)
        XCTAssertEqual(MBGlowChart.pick(x: 306, plot: plot, count: 31), 30)
        XCTAssertEqual(MBGlowChart.pick(x: 156, plot: plot, count: 31), 15)
        XCTAssertEqual(MBGlowChart.pick(x: 160, plot: plot, count: 31), 15)
        XCTAssertEqual(MBGlowChart.pick(x: -50, plot: plot, count: 31), 0)
        XCTAssertEqual(MBGlowChart.pick(x: 900, plot: plot, count: 31), 30)
        XCTAssertEqual(MBGlowChart.pick(x: 200, plot: plot, count: 1), 0)
        XCTAssertNil(MBGlowChart.pick(x: 200, plot: plot, count: 0))
        XCTAssertNil(MBGlowChart.pick(x: 200, plot: .zero, count: 5))
    }

    func testPhoneTileCountsReadPlainly() {
        XCTAssertEqual(PhoneHomeSummary.counted(0, "policy", "policies", none: "No cover"), "No cover")
        XCTAssertEqual(PhoneHomeSummary.counted(1, "policy", "policies", none: "No cover"), "1 policy")
        XCTAssertEqual(PhoneHomeSummary.counted(3, "policy", "policies", none: "No cover"), "3 policies")
    }
}
