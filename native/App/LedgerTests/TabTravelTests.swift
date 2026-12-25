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

    func testTheDropTrailsBehindTheFingerOnEveryTab() {
        for center in centers {
            let rest: TabDrop = TabDrop.make(at: center, raised: 0, velocity: 0, reduceMotion: false)
            XCTAssertEqual(rest.x, center, accuracy: 0.0001)
            for velocity in [8.0, -8.0] {
                let drop: TabDrop = TabDrop.make(at: center, raised: 0, velocity: velocity, reduceMotion: false)
                XCTAssertGreaterThan(drop.width, rest.width)
                XCTAssertLessThan(drop.height, rest.height)
                XCTAssertLessThan((drop.x - center) * velocity, 0)
                let lead: Double = drop.x + (velocity > 0 ? drop.width : -drop.width) / 2
                XCTAssertEqual(lead, center + (velocity > 0 ? rest.width : -rest.width) / 2, accuracy: 0.0001)
            }
            XCTAssertEqual(TabDrop.make(at: center, raised: 0, velocity: 8, reduceMotion: true), rest)
        }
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

    private let largestStep: Double = 0.12

    private func lane(_ travel: TabTravel, _ tab: AppTab) -> Double? {
        travel.offset(of: tab).map { (d: Double) -> Double in min(max(d, -1), 1) }
    }

    private func settledTravel(_ tab: AppTab, built: Bool) -> TabTravel {
        let bar: TabTravel = travel()
        if built { for each in MBTabOrder.barOrder { bar.mount(each) } }
        bar.go(to: tab, animated: false)
        return bar
    }

    private func watch(_ bar: TabTravel, to tab: AppTab, frames: Int = 240) -> (largest: Double, moved: Int) {
        var last: Double? = lane(bar, tab)
        var largest: Double = 0
        var moved: Int = 0
        for _ in 0..<frames {
            bar.step(1.0 / 120)
            let now: Double? = lane(bar, tab)
            if let now, let last {
                largest = max(largest, abs(now - last))
                if now != last { moved += 1 }
            }
            last = now ?? last
        }
        return (largest, moved)
    }

    private var pairs: [(AppTab, AppTab)] {
        MBTabOrder.barOrder.flatMap { (a: AppTab) -> [(AppTab, AppTab)] in
            MBTabOrder.barOrder.filter { $0 != a }.map { (a, $0) }
        }
    }

    private func check(_ result: (largest: Double, moved: Int), _ bar: TabTravel, _ to: AppTab, _ name: String) {
        XCTAssertGreaterThan(result.moved, 10, name)
        XCTAssertLessThan(result.largest, largestStep, name)
        XCTAssertEqual(bar.settled, to, name)
        XCTAssertEqual(bar.offset(of: to) ?? 9, 0, accuracy: 0.0001, name)
    }

    func testEveryWayOfChangingTabMoves() {
        XCTAssertEqual(pairs.count, 20)
        for (from, to) in pairs {
            for built in [true, false] {
                let tapped: TabTravel = settledTravel(from, built: built)
                tapped.go(to: to, animated: true)
                check(watch(tapped, to: to), tapped, to, "tap \(from.title) \(to.title) built \(built)")

                let linked: TabTravel = settledTravel(from, built: built)
                linked.follow(to, animated: true)
                check(watch(linked, to: to), linked, to, "link \(from.title) \(to.title) built \(built)")
            }
        }
    }

    func testDraggingToAnyTabFollowsTheFingerWithoutAJump() {
        for (from, to) in pairs {
            let bar: TabTravel = settledTravel(from, built: false)
            var finger: Double = Double(MBTabOrder.index(from))
            let goal: Double = Double(MBTabOrder.index(to))
            var last: Double? = nil
            var largest: Double = 0
            var time: Double = 0
            bar.beginDrag(finger: finger)
            while finger != goal {
                finger += min(max(goal - finger, -0.04), 0.04)
                time += 1.0 / 120
                bar.drag(finger: finger, time: time)
                bar.step(1.0 / 120)
                if let now = lane(bar, to) {
                    if let last { largest = max(largest, abs(now - last)) }
                    last = now
                }
            }
            for _ in 0..<60 {
                time += 1.0 / 120
                bar.drag(finger: goal, time: time)
                bar.step(1.0 / 120)
            }
            bar.endDrag()
            run(bar)
            XCTAssertLessThan(largest, largestStep, "\(from.title) \(to.title)")
            XCTAssertEqual(bar.settled, to, "\(from.title) \(to.title)")
        }
    }

    func testAPageNotYetBuiltIsBuiltBeforeItMoves() {
        let bar: TabTravel = travel()
        bar.go(to: .custom, animated: true)
        XCTAssertTrue(bar.mounted.contains(.custom))
        for _ in 0..<TabTravel.primeFrames {
            bar.step(1.0 / 120)
            XCTAssertEqual(bar.position, Double(MBTabOrder.index(.company)), accuracy: 0.0001)
        }
        bar.step(1.0 / 120)
        XCTAssertGreaterThan(bar.position, Double(MBTabOrder.index(.company)))
    }

    func testTheTabsBesideAFingerAreBuiltAtTouchDown() {
        let bar: TabTravel = travel()
        bar.beginDrag(finger: 2)
        XCTAssertTrue(bar.mounted.contains(.group))
        XCTAssertTrue(bar.mounted.contains(.phone))
    }

    private func clocked(_ bar: TabTravel, to tab: AppTab, every interval: Double, frame: Double) -> (seconds: Double, largest: Double) {
        var last: Double? = lane(bar, tab)
        var largest: Double = 0
        var now: Double = 100
        var seconds: Double = 0
        while bar.moving && seconds < 3 {
            now += interval
            seconds += interval
            bar.tick(at: now, frame: frame)
            let at: Double? = lane(bar, tab)
            if let at, let last { largest = max(largest, abs(at - last)) }
            last = at ?? last
        }
        return (seconds, largest)
    }

    func testEveryTabPairSettlesInTimeOnAFullAndASlowClock() {
        let clocks: [(interval: Double, limit: Double)] = [(1.0 / 120, largestStep), (1.0 / 30, 0.25)]
        for (from, to) in pairs {
            for clock in clocks {
                for built in [true, false] {
                    let bar: TabTravel = settledTravel(from, built: built)
                    bar.go(to: to, animated: true)
                    let result: (seconds: Double, largest: Double) = clocked(bar, to: to, every: clock.interval, frame: 1.0 / 120)
                    let name: String = "\(from.title) \(to.title) every \(clock.interval) built \(built)"
                    XCTAssertFalse(bar.moving, name)
                    XCTAssertEqual(bar.settled, to, name)
                    XCTAssertEqual(bar.offset(of: to) ?? 9, 0, accuracy: 0.0001, name)
                    XCTAssertLessThanOrEqual(result.seconds, 0.6, name)
                    XCTAssertLessThanOrEqual(result.largest, clock.limit, name)
                }
            }
        }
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
