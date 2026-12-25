import XCTest
import SwiftUI
import Observation
import GameCore
import Simulation
@testable import Ledger

@MainActor
final class NavigationCostTests: XCTestCase {
    private final class Flag: @unchecked Sendable {
        var raised = false
    }

    func testAPushInOneTabLeavesAnotherTabsPageAlone() {
        let store: GameStore = GameStore()
        let flag = Flag()
        withObservationTracking {
            _ = store.path(for: .group)
        } onChange: {
            flag.raised = true
        }
        store.setPhonePath([.gallery])
        XCTAssertEqual(store.phonePath, [.gallery])
        XCTAssertFalse(flag.raised)
    }

    func testWatchingWhetherThereIsAGameIsNotWokenByAChangeInsideIt() async {
        let store: GameStore = GameStore()
        _ = await store.newGame(name: "Cost", countryCode: "UK")
        XCTAssertTrue(store.hasEngine)
        let flag = Flag()
        withObservationTracking {
            _ = store.hasEngine
        } onChange: {
            flag.raised = true
        }
        store.engine = store.engine
        XCTAssertFalse(flag.raised)
        await store.quitToMenu()
        XCTAssertFalse(store.hasEngine)
        XCTAssertTrue(flag.raised)
    }

    func testACompanyPageIsWorkedOutBeforeItIsOpened() async throws {
        let store: GameStore = GameStore()
        store.engine = try GameEngine.showcase(wealthy: true)
        store.prepareCompanyScreens()
        let id: Int = try XCTUnwrap(store.engine?.state.companies.first { $0.status.isLive }?.id)
        let deadline = Date().addingTimeInterval(5)
        while store.keptSummaries["company.\(id)"] == nil && Date() < deadline { try await Task.sleep(nanoseconds: 20_000_000) }
        XCTAssertTrue(store.keptSummaries["company.\(id)"] is CompanyPageSummary)
    }

    func testARestingPageIsNotCutAndAMovingOneKeepsItsCornersOverTheSafeAreas() {
        let page = CGRect(x: 0, y: 0, width: 390, height: 763)
        let insets = EdgeInsets(top: 47, leading: 0, bottom: 34, trailing: 0)
        let resting: Path = MBTabStage(turn: 0, insets: insets).path(in: page)
        XCTAssertTrue(resting.contains(CGPoint(x: 1, y: -46)))
        XCTAssertTrue(resting.contains(CGPoint(x: 1, y: 796)))
        let moving: Path = MBTabStage(turn: 1, insets: insets).path(in: page)
        XCTAssertTrue(moving.contains(CGPoint(x: 195, y: -20)))
        XCTAssertTrue(moving.contains(CGPoint(x: 195, y: 770)))
        XCTAssertFalse(moving.contains(CGPoint(x: 1, y: 390)))
        XCTAssertFalse(moving.contains(CGPoint(x: 195, y: -46)))
    }

    func testEveryTabIsBuiltWhileIdleSoNoneIsBuiltDuringASlide() {
        let travel = TabTravel(settled: .company, drives: false)
        travel.configure(stops: MBTabOrder.barOrder, locked: [])
        for _ in 0..<MBTabOrder.barOrder.count {
            if let tab = travel.nextToWarm { travel.mount(tab) }
        }
        XCTAssertNil(travel.nextToWarm)
        XCTAssertEqual(travel.mounted, Set(MBTabOrder.barOrder))
    }
}
