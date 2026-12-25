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

    func testANamedSourceIsFoundAgain() {
        let mine: MBZoomID = source()
        MBZoomTaps.shared.register("worker.7", mine)
        XCTAssertEqual(MBZoomTaps.shared.source(named: "worker.7", in: space), mine)
        XCTAssertNil(MBZoomTaps.shared.source(named: "worker.8", in: space))
    }

    func testATappedTabNeverLeavesAnEmptyMoment() {
        for step in 0...20 {
            let lane = CGFloat(step) / 20
            XCTAssertEqual(MBTabStep.opacity(lane: lane, incoming: false), 1)
        }
        XCTAssertEqual(MBTabStep.opacity(lane: 1, incoming: true), 0, accuracy: 0.001)
        XCTAssertEqual(MBTabStep.opacity(lane: 0, incoming: true), 1, accuracy: 0.001)
        XCTAssertEqual(MBTabStep.opacity(lane: -0.4, incoming: true), 1, accuracy: 0.001)
    }

    func testTheReportGrowsFromTheButtonToTheWholeScreen() {
        let screen = CGRect(x: 0, y: 0, width: 390, height: 844)
        let button = CGRect(x: 165, y: 770, width: 60, height: 60)
        XCTAssertEqual(MBRiseShape(from: button, progress: 0).path(in: screen).boundingRect, button)
        XCTAssertTrue(MBRiseShape(from: button, progress: 1).path(in: screen).boundingRect.contains(screen))
    }

    func testADecisionCardNeverShowsABareQuestionMarkBesideItsSender() {
        XCTAssertNil(MBDecisionCard.sideMark(.glyph(MBEventFamily.decision.glyph)))
        if case .glyph(.gavel)? = MBDecisionCard.sideMark(.glyph(.gavel)) {} else { XCTFail("other marks stay") }
    }

    func testAFoldedAwayListTakesNoRoom() {
        let folding = mbFold(false, outgoing: Color.red.frame(width: 100, height: 40), incoming: Color.blue.frame(width: 100, height: 400))
        let host = UIHostingController(rootView: folding)
        XCTAssertEqual(host.sizeThatFits(in: CGSize(width: 100, height: 1000)).height, 40, accuracy: 0.5)
    }
}
