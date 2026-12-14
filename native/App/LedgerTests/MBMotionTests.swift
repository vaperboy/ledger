import SwiftUI
import XCTest
@testable import Ledger

@MainActor
final class MBMotionTests: XCTestCase {
    func testReduceMotionTurnsEnterIntoFade() {
        let ctx = MBMotionContext()
        ctx.reduceMotion = true
        XCTAssertEqual(
            String(describing: MBMotion.resolved(.enter, ctx)),
            String(describing: MBMotion.base(.fade).speed(1))
        )
    }

    func testReduceMotionKeepsPressDown() {
        let ctx = MBMotionContext()
        ctx.reduceMotion = true
        XCTAssertNotEqual(
            String(describing: MBMotion.resolved(.pressDown, ctx)),
            String(describing: MBMotion.base(.fade).speed(1))
        )
    }

    func testEveryCurveResolves() {
        let ctx = MBMotionContext()
        for c in MBMotion.Curve.allCases {
            _ = MBMotion.resolved(c, ctx)
        }
    }

    func testStagger() {
        XCTAssertEqual(MBMotion.stagger, 0.035)
    }

    func testStaggerEndsWhilePageSlidesIn() {
        for i in 0...200 {
            XCTAssertLessThanOrEqual(MBMotion.staggerDelay(index: i, reduceMotion: false), 0.15)
            XCTAssertEqual(MBMotion.staggerDelay(index: i, reduceMotion: true), 0)
        }
    }
}
