import XCTest
import GameCore
import Simulation
@testable import Ledger

final class DayReportRowsTests: XCTestCase {
    func testEveryRowStartsClosed() {
        let rows = DayReportOpenRows()
        XCTAssertFalse(rows.isOpen("revenue"))
        XCTAssertFalse(rows.isOpen("wages"))
    }

    func testATapOpensARowAndAnotherTapClosesIt() {
        var rows = DayReportOpenRows()
        rows.toggle("revenue")
        XCTAssertTrue(rows.isOpen("revenue"))
        XCTAssertFalse(rows.isOpen("wages"))
        rows.toggle("revenue")
        XCTAssertFalse(rows.isOpen("revenue"))
    }

    func testRowsOpenIndependently() {
        var rows = DayReportOpenRows()
        rows.toggle("revenue")
        rows.toggle("wages")
        rows.toggle("revenue")
        XCTAssertFalse(rows.isOpen("revenue"))
        XCTAssertTrue(rows.isOpen("wages"))
    }
}

final class DayReportLayoutTests: XCTestCase {
    private func line(_ id: String) -> DayReportLine {
        DayReportLine(id: id, label: id, amount: -1, countsInResult: true, businesses: [])
    }

    func testTheWeekAlwaysHasSevenSlotsWithWeekdayLetters() {
        let layout = DayReportWeekLayout(profits: [100, -50, 20], day: 5)
        XCTAssertEqual(layout.slots.count, 7)
        XCTAssertEqual(layout.slots.map(\.letter), ["S", "M", "T", "W", "T", "F", "S"])
        XCTAssertEqual(layout.slots.compactMap(\.value), [100, -50, 20])
        XCTAssertNil(layout.slots[0].value)
        XCTAssertLessThanOrEqual(DayReportWeekLayout.barWidth, 24)
    }

    func testTheWeekShowsOnlyFromThreeDays() {
        XCTAssertFalse(DayReportWeekLayout.shows([0, -3153]))
        XCTAssertTrue(DayReportWeekLayout.shows([0, -3153, 5]))
    }

    func testAZeroDayIsNeitherGainNorLoss() {
        XCTAssertEqual(DayReportWeekLayout.tone(0), .neutral)
        XCTAssertEqual(DayReportWeekLayout.tone(0.4), .neutral)
        XCTAssertEqual(DayReportWeekLayout.tone(-0.6), .loss)
        XCTAssertEqual(DayReportWeekLayout.tone(12), .gain)
    }

    func testLossesHangBelowTheZeroLine() {
        let layout = DayReportWeekLayout(profits: [300, -100, 0], day: 2)
        XCTAssertEqual(layout.above, 30, accuracy: 0.01)
        XCTAssertEqual(layout.below, 10, accuracy: 0.01)
    }

    func testSmallCostsShareOneRow() {
        let entries = DayReportEntry.entries(["revenue", "marketing", "equipment", "insurance", "other"].map(line))
        XCTAssertEqual(entries.map(\.id), ["revenue", "small", "other"])
        XCTAssertEqual(DayReportEntry.entries(["revenue", "marketing"].map(line)).map(\.id), ["revenue", "marketing"])
    }

    func testTheWordsFollowTheSignAndTheTotalIsPlain() {
        XCTAssertEqual(DayReportWords.caption(-3153), "lost today")
        XCTAssertEqual(DayReportWords.caption(20), "earned today")
        XCTAssertEqual(DayReportWords.caption(0), "today")
        XCTAssertEqual(DayReportWords.total, "Today\u{2019}s total")
    }

    func testTheChevronPointsDownWhenClosedAndUpWhenOpen() {
        XCTAssertEqual(DayReportWords.chevronTurn(open: false), 90)
        XCTAssertEqual(DayReportWords.chevronTurn(open: true), -90)
    }

    func testTheReportShowsWhatTomorrowBrings() throws {
        var engine = try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: 7, story: .fresh, tradeID: "cafe")
        let before = engine
        let out = engine.nextDay()
        var report = engine.dayReport(from: before, fresh: out.newMessages)
        report.nextDay = nil
        XCTAssertNil(report.nextDay.map(DayReportNext.line))
        report.nextDay = NextDayPromise(kind: .monthEnd, text: "the month ends")
        XCTAssertEqual(report.nextDay.map(DayReportNext.line), "Next day: the month ends")
    }

    func testOneBusinessIsNotGivenTheSameFigureTwice() {
        let business = DayReportBusinessLine(id: 1, name: "Cafe", currencyCode: "NOK", amount: -10, homeAmount: -10, items: [], reason: nil)
        var line = DayReportLine(id: "other", label: "Running costs", amount: -10, countsInResult: true, businesses: [business])
        XCTAssertTrue(DayReportWords.showsBusinessFigure(line, companies: 1))
        line.note = "A day\u{2019}s share."
        XCTAssertFalse(DayReportWords.showsBusinessFigure(line, companies: 1))
        XCTAssertTrue(DayReportWords.showsBusinessFigure(line, companies: 2))
    }
}
