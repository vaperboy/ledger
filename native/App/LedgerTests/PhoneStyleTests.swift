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

    func testInsideThePhoneInksAndGoldFollowTheAppsLook() {
        let look: MBAppLook = .bank
        let palette: MBPalette = MBPalette.inside(look)
        let accent: MBAccent = look.accentPair
        XCTAssertEqual(palette.ink(MB.ink, accent), look.ink)
        XCTAssertEqual(palette.ink(MB.inkFaint, accent), look.inkSoft)
        XCTAssertEqual(palette.ink(MB.brass, accent), look.accent)
        XCTAssertEqual(palette.ink(MB.brassInk, accent), look.onAccent)
        XCTAssertEqual(palette.ink(MB.gain, accent), look.gain)
        XCTAssertEqual(palette.ink(MB.loss, accent), look.loss)
        XCTAssertEqual(palette.ink(MB.caution, accent), look.warn)
        XCTAssertEqual(palette.ground, look.ground)
    }

    func testEveryPhoneRouteWearsItsAppsAccent() {
        XCTAssertEqual(NavRoute.app(.bank).phoneApp, .bank)
        XCTAssertEqual(NavRoute.loanTalk(nil).phoneApp, .bank)
        XCTAssertEqual(NavRoute.app(.market).phoneApp, .market)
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

    func testPhoneAppsAreSmallIconsFourARow() {
        XCTAssertEqual(PhoneHomeFit.columns, 5)
        XCTAssertLessThanOrEqual(PhoneHomeFit.icon, 64)
    }

    func testEveryPhoneAppHasItsOwnIconColour() {
        let fills: Set<Color> = Set(PhoneApp.launcher.map { (a: PhoneApp) -> Color in MBAppIcon.fill(a) })
        XCTAssertEqual(fills.count, PhoneApp.launcher.count)
    }
}
