import XCTest
import Simulation
@testable import Ledger

@MainActor
final class EventCenterTests: XCTestCase {
    private func toast(_ text: String) -> MBEvent { .toast(text, tone: .neutral) }

    func testOneToastVisibleAtATime() {
        let c = MBEventCenter()
        c.post(toast("one"))
        c.post(toast("two"))
        c.post(toast("three"))
        XCTAssertEqual(c.toasts.map(\.text), ["one"])
        c.dismissToast(c.toasts[0].id)
        XCTAssertEqual(c.toasts.map(\.text), ["two"])
    }

    func testSameTextWithinThreeSecondsIsOne() {
        let c = MBEventCenter()
        c.post(toast("same"))
        c.post(toast("same"))
        XCTAssertEqual(c.toasts.count, 1)
    }

    func testMoreThanFourWaitingCollapse() {
        let c = MBEventCenter()
        for i in 1...7 { c.post(toast("line \(i)")) }
        XCTAssertEqual(c.toasts.count, 1)
        c.dismissToast(c.toasts[0].id)
        XCTAssertEqual(c.toasts.last?.text, "5 more updates")
    }

    func testNothingShowsBehindTheStartMenu() {
        let c = MBEventCenter()
        c.setStartCovers(true)
        c.post(toast("waits"))
        c.post(MBEvent(level: .alarm, family: .moneyIn, title: "Alarm", text: "Now."))
        c.resetAll()
        c.post(toast("after reset"))
        XCTAssertTrue(c.toasts.isEmpty)
        XCTAssertNil(c.stage)
        c.setStartCovers(false)
        XCTAssertEqual(c.toasts.map(\.text), ["after reset"])
    }

    func testHoldBuffersToastsAndCards() {
        let c = MBEventCenter()
        c.hold()
        c.post(toast("held"))
        c.post(MBEvent(level: .card, family: .moneyIn, title: "Paid", text: "In full."))
        XCTAssertEqual(c.toasts.count, 0)
        XCTAssertEqual(c.heldToasts.count, 1)
        XCTAssertTrue(c.cards.isEmpty)
        c.releaseCards()
        XCTAssertEqual(c.cards.count, 1)
    }

    func testShowOutsideCaptureMakesAToast() {
        let store = GameStore()
        store.show("Saved: Sounds", tone: "n")
        XCTAssertEqual(store.events.toasts.count, 1)
    }

    private func ev(_ row: EventRow?, _ level: MBEventLevel, _ id: String) -> MBEvent {
        var e = MBEvent(id: id, level: level, family: .decision, title: id, text: "")
        e.row = row
        return e
    }

    func testAlarmDropsToastsAndTakesStage() {
        let c = MBEventCenter()
        c.post(toast("one"))
        c.post(ev(.forcedSale, .alarm, "a"))
        XCTAssertTrue(c.toasts.isEmpty)
        XCTAssertEqual(c.stage?.id, "a")
    }

    private func settle() async throws { try await Task.sleep(for: .milliseconds(100)) }

    func testAlarmWaitsForTask() async throws {
        let c = MBEventCenter()
        c.beginTask("sheet")
        c.post(ev(.forcedSale, .alarm, "a"))
        XCTAssertNil(c.stage)
        c.endTask("sheet")
        try await settle()
        XCTAssertEqual(c.stage?.id, "a")
    }

    func testClosingATaskNeverStagesInsideTheSameRedraw() async throws {
        let c = MBEventCenter()
        c.beginTask("talk")
        c.post(ev(.companySold, .moment, "m"))
        c.endTask("talk")
        XCTAssertNil(c.stage)
        try await settle()
        XCTAssertEqual(c.stage?.id, "m")
    }

    func testADayTurnRightAfterATaskKeepsItsHold() async throws {
        let c = MBEventCenter()
        c.beginTask("talk")
        c.post(ev(.companySold, .moment, "m"))
        c.endTask("talk")
        c.hold()
        try await settle()
        XCTAssertNil(c.stage)
        c.endHold()
        XCTAssertEqual(c.stage?.id, "m")
    }

    func testGameOverAlarmIgnoresTask() {
        let c = MBEventCenter()
        c.beginTask("sheet")
        c.post(ev(.gameOver, .alarm, "g"))
        XCTAssertEqual(c.stage?.id, "g")
    }

    func testMomentWaitsForCover() {
        let c = MBEventCenter()
        c.setCovered(true)
        c.post(ev(.companySold, .moment, "m"))
        XCTAssertNil(c.stage)
        c.setCovered(false)
        XCTAssertEqual(c.stage?.id, "m")
    }

    func testMomentDoesNotReplaceMoment() {
        let c = MBEventCenter()
        c.post(ev(.companySold, .moment, "m1"))
        c.post(ev(.contractSigned, .moment, "m2"))
        XCTAssertEqual(c.stage?.id, "m1")
        XCTAssertEqual(c.waitingMoments.map { $0.id }, ["m2"])
    }

    func testAlarmWaitsBehindMomentOnStage() {
        let c = MBEventCenter()
        c.post(ev(.companySold, .moment, "m"))
        c.post(ev(.forcedSale, .alarm, "a"))
        XCTAssertEqual(c.stage?.id, "m")
        XCTAssertEqual(c.waitingAlarms.map { $0.id }, ["a"])
        c.resolve("m")
        XCTAssertEqual(c.stage?.id, "a")
    }

    func testQuestionsComeBeforeAlarmsAndMomentsAndNothingShowsTwice() {
        let c = MBEventCenter()
        var asking = true
        c.questionsPending = { asking }
        c.post(ev(.companySold, .moment, "m"))
        c.post(ev(.forcedSale, .alarm, "a"))
        XCTAssertNil(c.stage)
        XCTAssertFalse(c.alarmPending)
        asking = false
        c.questionsChanged()
        XCTAssertEqual(c.stage?.id, "a")
        c.resolve("a")
        XCTAssertEqual(c.stage?.id, "m")
        c.resolve("m")
        c.questionsChanged()
        XCTAssertNil(c.stage)
    }

    func testMomentGroupsOrder() {
        let c = MBEventCenter()
        c.hold()
        c.post(ev(.levelUp, .moment, "level"))
        c.post(ev(.companySold, .moment, "sold"))
        c.endHold()
        XCTAssertEqual(c.stage?.id, "sold")
        c.resolve("sold")
        XCTAssertEqual(c.stage?.id, "level")
    }

    func testHoldFoldsMomentsIntoAlsoToday() {
        let c = MBEventCenter()
        c.hold()
        for i in 1...5 { c.post(ev(.companySold, .moment, "m\(i)")) }
        c.endHold()
        XCTAssertEqual(c.stage?.id, "m1")
        XCTAssertEqual(c.waitingMoments.count, 2)
        XCTAssertEqual(c.waitingMoments[1].row, .alsoToday)
        XCTAssertEqual(c.waitingMoments[1].moment?.closingList.count, 3)
    }

    func testSameIDWithinTenSecondsIsIgnored() {
        let c = MBEventCenter()
        c.post(ev(.companySold, .moment, "x"))
        c.resolve("x")
        c.post(ev(.companySold, .moment, "x"))
        XCTAssertNil(c.stage)
    }

    func testGameOverClearsAndBlocks() {
        let c = MBEventCenter()
        c.post(toast("one"))
        c.post(ev(.forcedSale, .alarm, "a"))
        c.beginGameOver()
        XCTAssertTrue(c.toasts.isEmpty)
        XCTAssertNil(c.stage)
        c.post(toast("late"))
        XCTAssertTrue(c.toasts.isEmpty)
        XCTAssertNotNil(c.gameOverStarted)
    }

    func testCardOffHomeRaisesBadge() {
        let c = MBEventCenter()
        c.onHome = false
        c.post(MBEvent(level: .card, family: .moneyIn, title: "Paid", text: ""))
        XCTAssertEqual(c.homeBadge, 1)
        c.onHome = true
        XCTAssertEqual(c.homeBadge, 0)
    }

    func testPersistedAlarmSurvivesNewCenter() {
        let key = "t" + UUID().uuidString
        let c = MBEventCenter()
        c.saveKey = key
        var a = ev(.stormDamage, .alarm, "p")
        a.persists = true
        c.post(a)
        let d = MBEventCenter()
        d.saveKey = key
        XCTAssertEqual(d.storedAlarms().map { $0.id }, ["p"])
        c.resolve("p")
        XCTAssertTrue(d.storedAlarms().isEmpty)
    }
}
