import SwiftUI
import XCTest
@testable import Ledger

@MainActor
final class MotionFlowTests: XCTestCase {
    private lazy var space: Namespace.ID = Namespace().wrappedValue

    private func source() -> MBZoomID { MBZoomID(space: space, token: UUID()) }

    override func setUp() {
        super.setUp()
        MBZoomTaps.shared.forget()
    }

    func testAPageGrowsOutOfWhatWasJustPressed() {
        let pressed: MBZoomID = source()
        let now = Date()
        MBZoomTaps.shared.note(pressed, at: now)
        MBZoomTaps.shared.claim(.company(4), still: false, now: now.addingTimeInterval(0.2))
        XCTAssertEqual(MBZoomTaps.shared.claimed(.company(4)), pressed)
    }

    func testAPageNobodyPressedForOpensPlainly() {
        let now = Date()
        MBZoomTaps.shared.note(source(), at: now)
        MBZoomTaps.shared.claim(.company(5), still: false, now: now.addingTimeInterval(MBZoomTaps.window + 0.1))
        XCTAssertNil(MBZoomTaps.shared.claimed(.company(5)))
    }

    func testReduceMotionAndStepFlowsNeverGrow() {
        let now = Date()
        MBZoomTaps.shared.note(source(), at: now)
        MBZoomTaps.shared.claim(.company(6), still: true, now: now)
        MBZoomTaps.shared.claim(.newCompany, still: false, now: now)
        XCTAssertNil(MBZoomTaps.shared.claimed(.company(6)))
        XCTAssertNil(MBZoomTaps.shared.claimed(.newCompany))
        XCTAssertFalse(NavRoute.homeDesigns.zooms)
    }

    func testAGrownPageClosesFromTheEdgeOnly() {
        XCTAssertEqual(ZoomGesture.kind("com.apple.UIKit.ZoomInteractiveDismissSwipeDown"), .blocked)
        XCTAssertEqual(ZoomGesture.kind("com.apple.UIKit.ZoomInteractiveDismissPinch"), .blocked)
        XCTAssertEqual(ZoomGesture.kind("com.apple.UIKit.ZoomInteractiveDismissLeadingEdgePan"), .edge)
        XCTAssertEqual(ZoomGesture.kind(nil), .other)
    }

    private func spot(_ frame: CGRect) -> MBZoomSpot {
        let spot = MBZoomSpot()
        spot.source = source()
        spot.frame = frame
        MBZoomTaps.shared.show(spot)
        return spot
    }

    func testAPageGrowsOutOfWhatTheFingerIsOnBeforeAnyPressIsNoted() {
        let card: MBZoomSpot = spot(CGRect(x: 0, y: 0, width: 160, height: 200))
        let button: MBZoomSpot = spot(CGRect(x: 10, y: 150, width: 60, height: 30))
        defer {
            MBZoomTaps.shared.hide(card)
            MBZoomTaps.shared.hide(button)
        }
        let now = Date()
        MBZoomTaps.shared.touch(at: CGPoint(x: 100, y: 50), now: now)
        MBZoomTaps.shared.claim(.company(9), still: false, now: now)
        XCTAssertEqual(MBZoomTaps.shared.claimed(.company(9)), card.source)
        MBZoomTaps.shared.touch(at: CGPoint(x: 20, y: 160), now: now)
        MBZoomTaps.shared.claim(.company(10), still: false, now: now)
        XCTAssertEqual(MBZoomTaps.shared.claimed(.company(10)), button.source)
        MBZoomTaps.shared.touch(at: CGPoint(x: 900, y: 900), now: now)
        MBZoomTaps.shared.claim(.company(11), still: false, now: now)
        XCTAssertNil(MBZoomTaps.shared.claimed(.company(11)))
        MBZoomTaps.shared.touch(at: CGPoint(x: 100, y: 50), now: now)
        MBZoomTaps.shared.claim(.company(12), still: false, now: now.addingTimeInterval(MBZoomTaps.window + 0.1))
        XCTAssertNil(MBZoomTaps.shared.claimed(.company(12)))
    }

    func testTheBarNeverPassesThroughGreyBetweenALightAndADarkPage() {
        let dark = TabShades(bar: .black, ink: .white, accent: .white, accentInk: .black, ground: .black)
        let light = TabShades(bar: .white, ink: .black, accent: .black, accentInk: .white, ground: .white)
        for step in 0...10 {
            let mixed: TabShades = TabShades.blend(light, dark, Double(step) / 10)
            XCTAssertTrue(mixed.bar == light.bar || mixed.bar == dark.bar)
        }
        XCTAssertTrue(TabShades.flips(["home": light], ["home": dark]))
        XCTAssertFalse(TabShades.flips(["home": dark], ["home": dark]))
    }

    func testTheLogoAndThePhoneIconsAreThereOnTheFirstFrame() throws {
        let logo: MBArtKey = try XCTUnwrap(TradeArt.logo(LogoTile.drawn(logoID: "", tradeID: "cafe")))
        let source: ArtSource = try XCTUnwrap(MBArt.source(logo))
        XCTAssertNotNil(ArtLoader.shared.ready(source, pixels: ReadyPicture.pixels(side: 40, scale: 3), scale: 3))
        for app in PhoneApp.allCases where ArtIndex.has(MBAppIcon.picture(app)) {
            let icon: ArtSource = try XCTUnwrap(MBArt.source(.file(MBAppIcon.picture(app))))
            XCTAssertNotNil(ArtLoader.shared.ready(icon, pixels: ReadyPicture.pixels(side: 56, scale: 3), scale: 3), app.title)
        }
    }

    func testANamedSourceIsFoundAgain() {
        let mine: MBZoomID = source()
        MBZoomTaps.shared.register("worker.7", mine)
        XCTAssertEqual(MBZoomTaps.shared.source(named: "worker.7", in: space), mine)
        XCTAssertNil(MBZoomTaps.shared.source(named: "worker.8", in: space))
    }

    func testATappedTabCrossesOverWhicheverPageIsOnTop() {
        for step in 0...20 {
            let travelled = CGFloat(step) / 20
            let old = MBTabStep.opacity(lane: -travelled, incoming: false)
            let new = MBTabStep.opacity(lane: 1 - travelled, incoming: true)
            XCTAssertGreaterThan(max(old, new), 0.3)
        }
        XCTAssertEqual(MBTabStep.opacity(lane: 0, incoming: false), 1, accuracy: 0.001)
        XCTAssertEqual(MBTabStep.opacity(lane: -0.8, incoming: false), 0, accuracy: 0.001)
        XCTAssertEqual(MBTabStep.opacity(lane: 1, incoming: true), 0, accuracy: 0.001)
        XCTAssertEqual(MBTabStep.opacity(lane: 0, incoming: true), 1, accuracy: 0.001)
    }

    func testTheReportGrowsFromTheButtonToTheWholeScreen() {
        let screen = CGRect(x: 0, y: 0, width: 390, height: 844)
        let button = CGRect(x: 165, y: 770, width: 60, height: 60)
        XCTAssertEqual(MBRiseShape(from: button, progress: 0).path(in: screen).boundingRect, button)
        XCTAssertTrue(MBRiseShape(from: button, progress: 1).path(in: screen).boundingRect.contains(screen))
    }

    func testAFoldedAwayListTakesNoRoom() {
        let folding = mbFold(false, outgoing: Color.red.frame(width: 100, height: 40), incoming: Color.blue.frame(width: 100, height: 400))
        let host = UIHostingController(rootView: folding)
        XCTAssertEqual(host.sizeThatFits(in: CGSize(width: 100, height: 1000)).height, 40, accuracy: 0.5)
    }
}
