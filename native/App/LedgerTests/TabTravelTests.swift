import XCTest
import SwiftUI
@testable import Ledger

@MainActor
final class TabTravelTests: XCTestCase {
    private let centers: [Double] = [54, 125, 196, 267, 338]

    private func travel() -> TabTravel {
        let travel: TabTravel = TabTravel(settled: .company, drives: false)
        travel.configure(stops: MBTabOrder.barOrder, locked: [])
        return travel
    }

    private func run(_ travel: TabTravel, seconds: Double = 2) {
        for _ in 0..<Int(seconds * 120) where !travel.dragging { travel.step(1.0 / 120) }
    }

    func testPositionFollowsTheFinger() {
        XCTAssertEqual(TabTrack.position(x: 54, centers: centers), 0, accuracy: 0.0001)
        XCTAssertEqual(TabTrack.position(x: 196, centers: centers), 2, accuracy: 0.0001)
        XCTAssertEqual(TabTrack.position(x: 231.5, centers: centers), 2.5, accuracy: 0.0001)
        XCTAssertEqual(TabTrack.position(x: 18.5, centers: centers), -0.5, accuracy: 0.0001)
        XCTAssertEqual(TabTrack.x(position: 2.5, centers: centers), 231.5, accuracy: 0.0001)
    }

    func testReleaseUsesPositionAndSpeed() {
        let all: [Int] = [0, 1, 2, 3, 4]
        XCTAssertEqual(TabSettle.pick(position: 2.3, velocity: 0, reachable: all), 2)
        XCTAssertEqual(TabSettle.pick(position: 2.3, velocity: 6, reachable: all), 3)
        XCTAssertEqual(TabSettle.pick(position: 2.7, velocity: -6, reachable: all), 2)
        XCTAssertEqual(TabSettle.pick(position: 2.0, velocity: 100, reachable: all), 2)
    }

    func testLockedTabsResistAndAreNeverPicked() {
        let open: [Int] = [0, 1, 2, 3]
        let pushed: Double = TabSettle.resisted(4, reachable: open)
        XCTAssertGreaterThan(pushed, 3)
        XCTAssertLessThan(pushed, 3.3)
        XCTAssertEqual(TabSettle.pick(position: pushed, velocity: 20, reachable: open), 3)
        XCTAssertEqual(TabSettle.aimed(at: 4, reachable: open, count: 5), 4)
        XCTAssertNil(TabSettle.aimed(at: 3, reachable: open, count: 5))

        let bar: TabTravel = travel()
        bar.configure(stops: MBTabOrder.barOrder, locked: [.custom])
        bar.beginDrag(finger: 2)
        bar.drag(finger: 4, time: 1)
        XCTAssertEqual(bar.endDrag(), .custom)
        run(bar)
        XCTAssertEqual(bar.settled, .phone)
    }

    func testTapOverSeveralTabsShowsNothingBetween() {
        let bar: TabTravel = travel()
        bar.go(to: .company, animated: false)
        bar.go(to: .build, animated: false)
        var arrived: [AppTab] = []
        bar.onArrive = { (tab: AppTab) in arrived.append(tab) }
        bar.go(to: .custom, animated: true)
        for _ in 0..<12 {
            bar.step(1.0 / 120)
            XCTAssertNil(bar.offset(of: .group))
            XCTAssertNil(bar.offset(of: .company))
            XCTAssertNil(bar.offset(of: .phone))
        }
        XCTAssertEqual(bar.blend.from, .build)
        XCTAssertEqual(bar.blend.to, .custom)
        run(bar)
        XCTAssertEqual(arrived, [.custom])
        XCTAssertEqual(bar.position, 4, accuracy: 0.0001)
        XCTAssertEqual(bar.offset(of: .custom) ?? 9, 0, accuracy: 0.0001)
    }

    func testACaughtSlideDoesNotJump() {
        let bar: TabTravel = travel()
        bar.go(to: .build, animated: false)
        bar.go(to: .custom, animated: true)
        for _ in 0..<10 { bar.step(1.0 / 120) }
        let position: Double = bar.position
        let page: Double = bar.offset(of: .custom) ?? 9
        bar.beginDrag(finger: 1)
        bar.drag(finger: 1, time: 1)
        XCTAssertEqual(bar.position, position, accuracy: 0.0001)
        XCTAssertEqual(bar.offset(of: .custom) ?? 9, page, accuracy: 0.0001)
    }

    func testDragAndReturnStaysPut() {
        let bar: TabTravel = travel()
        var arrived: [AppTab] = []
        bar.onArrive = { (tab: AppTab) in arrived.append(tab) }
        bar.beginDrag(finger: 2)
        bar.drag(finger: 2.8, time: 1)
        bar.drag(finger: 2.1, time: 2)
        bar.drag(finger: 2.1, time: 3)
        bar.endDrag()
        run(bar)
        XCTAssertEqual(bar.settled, .company)
        XCTAssertEqual(arrived, [])
    }

    func testPassingATabIsReportedOnce() {
        let bar: TabTravel = travel()
        var passes: Int = 0
        bar.onPass = { passes += 1 }
        bar.beginDrag(finger: 2)
        for (i, finger) in [2.2, 2.6, 2.8, 3.1].enumerated() { bar.drag(finger: finger, time: Double(i)) }
        XCTAssertEqual(passes, 1)
    }

    private var palettes: [TabShades] {
        var all: [TabPalette] = MBAppLook.all.map { (look: MBAppLook) -> TabPalette in TabPalette(look: look) }
        all.append(.store)
        all.append(TabPalette(bar: Color(hex: 0xFFFCFA, opacity: 0.94), ink: Color(hex: 0x1B1A22), accent: Color(hex: 0x2F6FED), accentInk: Color(hex: 0xFFFFFF), ground: Color(hex: 0xEEEAE4)))
        all.append(TabPalette(bar: Color(hex: 0x0D111C, opacity: 0.86), ink: Color(hex: 0xFFFFFF), accent: Color(hex: 0xF2C14E), accentInk: Color(hex: 0x15131B), ground: Color(hex: 0x0B0F18)))
        return all.map { (p: TabPalette) -> TabShades in TabShades(p) }
    }

    func testTextStaysReadableBetweenEveryPairOfPages() {
        let all: [TabShades] = palettes
        for a in all {
            for b in all {
                for step in 0...10 {
                    let mixed: TabShades = TabShades.blend(a, b, Double(step) / 10)
                    XCTAssertGreaterThanOrEqual(mixed.ink.contrast(mixed.bar), TabShades.readable)
                    XCTAssertGreaterThanOrEqual(mixed.accentInk.contrast(mixed.accent), TabShades.readable)
                }
            }
        }
    }
}
